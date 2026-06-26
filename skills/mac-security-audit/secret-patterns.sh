#!/usr/bin/env bash
# =============================================================================
# secret-patterns.sh — общие паттерны секретов для аудита и redaction.
# Подключается (source) из mac-security-audit.sh и redact-agent-secrets.sh,
# чтобы оба использовали ОДИН набор паттернов.
#
# Два уровня (precision vs recall):
#   STRICT  (по умолчанию) — vendor-токены с префиксами + JWT + Telegram +
#           connection strings + PEM. Высокая точность, мало ложных.
#   GENERIC (опт-ин, --aggressive) — присваивания вида api_key=/secret=/
#           password=/token=. Ловит больше, но даёт ложные (упоминания в коде,
#           обсуждениях). Для redaction безопасно (значение → [REDACTED]).
#
# Чего НЕ ловит даже generic: «голые» высокоэнтропийные строки без префикса
# (например AWS secret access key — 40 символов base64). Для них нужен
# энтропийный анализ — используй gitleaks/trufflehog (см. README).
# =============================================================================

# --- STRICT детект (rg/Rust и grep -E совместимо; без (?i) и lookaround) ------
# Апострофы не используем (логи — JSON с двойными кавычками).
SECRET_DETECT_RE='sk-ant-[A-Za-z0-9_-]{20}|sk-(proj|svcacct|admin)-[A-Za-z0-9_-]{20}|sk-or-v1-[a-f0-9]{32}|sk-[A-Za-z0-9]{32}|gh[posru]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{30}|glpat-[A-Za-z0-9_-]{20}|A[KS]IA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|ya29\.[A-Za-z0-9_-]{20}|xox[baprs]-[A-Za-z0-9-]{12}|(sk|pk|rk)_(live|test)_[A-Za-z0-9]{16}|SG\.[A-Za-z0-9_-]{22}\.[A-Za-z0-9_-]{43}|(SK|AC)[0-9a-f]{32}|npm_[A-Za-z0-9]{36}|dop_v1_[a-f0-9]{64}|[0-9]{8,10}:[A-Za-z0-9_-]{35}|eyJ[A-Za-z0-9_=-]{8,}\.[A-Za-z0-9_=-]{8,}\.[A-Za-z0-9_=-]{6,}|(postgres|postgresql|mysql|mongodb\+srv|mongodb|redis|rediss|amqp)://[^:@/[:space:]]+:[^@/[:space:]]{3,}@|-----BEGIN [A-Z ]*PRIVATE KEY-----'

# STRICT не использует (?i)/lookaround, поэтому grep-вариант совпадает.
SECRET_DETECT_RE_GREP="$SECRET_DETECT_RE"

# --- GENERIC детект (только rg/Rust — содержит (?i:…)) ------------------------
SECRET_GENERIC_RE='(?i:api[_-]?key|secret|token|passwd|password|access[_-]?key|client[_-]?secret|auth[_-]?token)[[:space:]"]{0,3}[:=][[:space:]"]{0,3}[A-Za-z0-9_./+~-]{8,}'

# --- STRICT redaction (perl на месте; порядок: специфичное → общее) ----------
read -r -d '' REDACT_PERL_PROGRAM <<'PERL_EOF' || true
s/sk-ant-[A-Za-z0-9_-]{20,}/sk-ant-[REDACTED]/g;
s/sk-(proj|svcacct|admin)-[A-Za-z0-9_-]{20,}/sk-$1-[REDACTED]/g;
s/sk-or-v1-[a-f0-9]{32,}/sk-or-v1-[REDACTED]/g;
s/sk-[A-Za-z0-9]{32,}/sk-[REDACTED]/g;
s/(gh[posru]_)[A-Za-z0-9]{36,}/$1\[REDACTED\]/g;
s/github_pat_[A-Za-z0-9_]{30,}/github_pat_[REDACTED]/g;
s/glpat-[A-Za-z0-9_-]{20,}/glpat-[REDACTED]/g;
s/(A[KS]IA)[0-9A-Z]{16}/$1\[REDACTED\]/g;
s/AIza[0-9A-Za-z_-]{35}/AIza[REDACTED]/g;
s/ya29\.[A-Za-z0-9_-]{20,}/ya29.[REDACTED]/g;
s/xox([baprs])-[A-Za-z0-9-]{12,}/xox$1-[REDACTED]/g;
s/(sk|pk|rk)_(live|test)_[A-Za-z0-9]{16,}/$1_$2_[REDACTED]/g;
s/SG\.[A-Za-z0-9_-]{22}\.[A-Za-z0-9_-]{43}/SG.[REDACTED]/g;
s/(SK|AC)[0-9a-f]{32}/$1\[REDACTED\]/g;
s/npm_[A-Za-z0-9]{36}/npm_[REDACTED]/g;
s/dop_v1_[a-f0-9]{64}/dop_v1_[REDACTED]/g;
s/([0-9]{8,10}):[A-Za-z0-9_-]{35,}/$1:[REDACTED-TELEGRAM]/g;
s/eyJ[A-Za-z0-9_=-]{8,}\.[A-Za-z0-9_=-]{8,}\.[A-Za-z0-9_=-]{6,}/[REDACTED-JWT]/g;
s#((?:postgres|postgresql|mysql|mongodb\+srv|mongodb|redis|rediss|amqp)://[^:@/\s]+:)[^@/\s]{3,}@#${1}[REDACTED]\@#g;
PERL_EOF

# --- GENERIC redaction (применяется дополнительно при --aggressive) ----------
read -r -d '' REDACT_PERL_GENERIC <<'PERL_EOF' || true
s/(?i)((?:api[_-]?key|secret|token|passwd|password|access[_-]?key|client[_-]?secret|auth[_-]?token)["\x27 ]{0,3}[:=]["\x27 ]{0,3})[A-Za-z0-9_.\/+~-]{8,}/${1}[REDACTED]/g;
PERL_EOF

# redact_file <файл> — STRICT по умолчанию; при REDACT_AGGRESSIVE=1 ещё и generic.
redact_file() {
  perl -i -pe "$REDACT_PERL_PROGRAM" "$1" 2>/dev/null || return 1
  # PEM приватные ключи — отдельным slurp-проходом (-0777), т.к. бывают многострочными
  perl -i -0777 -pe 's/-----BEGIN[A-Z0-9 ]*PRIVATE KEY-----.*?-----END[A-Z0-9 ]*PRIVATE KEY-----/[REDACTED-PRIVATE-KEY]/gs' "$1" 2>/dev/null
  [ "${REDACT_AGGRESSIVE:-0}" = "1" ] && perl -i -pe "$REDACT_PERL_GENERIC" "$1" 2>/dev/null
  return 0
}
