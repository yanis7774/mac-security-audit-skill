#!/usr/bin/env bash
# =============================================================================
# redact-agent-secrets.sh — вычистка (redaction) токенов из логов ИИ-агентов
# БЕЗ удаления самих логов и истории сессий.
# -----------------------------------------------------------------------------
# ⚠ В ОТЛИЧИЕ от mac-security-audit.sh, этот скрипт ИЗМЕНЯЕТ файлы: заменяет
# найденные токены на [REDACTED], сохраняя префикс-тип и всю остальную историю.
# Перед изменением ОБЯЗАТЕЛЬНО делает резервную копию.
#
#   ./redact-agent-secrets.sh                        # DRY-RUN (НЕ меняет)
#   ./redact-agent-secrets.sh --apply                # бэкап + замена (STRICT: vendor+JWT+Telegram+conn+PEM)
#   ./redact-agent-secrets.sh --apply --aggressive   # + generic api_key/secret/password= (больше, но шумнее)
#
# Сканируются: ~/.claude/projects, ~/.claude/history.jsonl, ~/.codex/sessions,
# ~/.codex/archived_sessions, Cursor/User/History, ~/.aider
# (.windsurf исключён — там ложные срабатывания в node_modules расширений).
#
# Замечание: redaction убирает секреты с диска, но НЕ заменяет ротацию. Ключ,
# который уже светился, лучше всё равно перевыпустить.
# =============================================================================

APPLY=0; AGGR=0
for a in "$@"; do
  case "$a" in
    --apply) APPLY=1;;
    --aggressive) AGGR=1;;
    --help|-h) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
  esac
done

have(){ command -v "$1" >/dev/null 2>&1; }

# Общий расширенный набор паттернов + функция redact_file (лежит в папке скилла)
_SPDIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../skills/mac-security-audit" 2>/dev/null && pwd)"
if [ -f "$_SPDIR/secret-patterns.sh" ]; then . "$_SPDIR/secret-patterns.sh"; else echo "Не найден secret-patterns.sh ($_SPDIR)"; exit 1; fi
RE="$SECRET_DETECT_RE"
RE_GREP="${SECRET_DETECT_RE_GREP:-$RE}"
# режим: STRICT (по умолчанию) или + generic присваивания (--aggressive)
if [ "$AGGR" = 1 ]; then export REDACT_AGGRESSIVE=1; DET="$RE|$SECRET_GENERIC_RE"; else DET="$RE"; fi
echo "Режим: $([ "$AGGR" = 1 ] && echo 'AGGRESSIVE (+ generic api_key/secret/password=…, возможны ложные)' || echo 'STRICT (vendor+JWT+Telegram+conn+PEM)')"

DIRS=("$HOME/.claude/projects" "$HOME/.claude/history.jsonl" "$HOME/.codex/sessions" "$HOME/.codex/archived_sessions" "$HOME/Library/Application Support/Cursor/User/History" "$HOME/.aider")
EXIST=(); for d in "${DIRS[@]}"; do [ -e "$d" ] && EXIST+=("$d"); done
[ ${#EXIST[@]} -eq 0 ] && { echo "Логи агентов не найдены — чистить нечего."; exit 0; }

# Список файлов с токенами (rg быстрый; fallback на grep)
if have rg; then
  FILES="$(rg -l --no-messages -g '!node_modules' -g '!*EXAMPLE*' -e "$DET" "${EXIST[@]}" 2>/dev/null)"
else
  FILES="$(grep -rIlE --exclude-dir=node_modules "$RE_GREP" "${EXIST[@]}" 2>/dev/null)"
fi
# Идемпотентность: отбросить файлы, где остались ТОЛЬКО плейсхолдеры [REDACTED]
# (например connection-string detect ловит postgres://u:[REDACTED]@ как «пароль»).
if have rg && [ -n "$FILES" ]; then
  FILES="$(printf '%s\n' "$FILES" | while IFS= read -r f; do
    [ -n "$f" ] || continue
    rg -o --no-messages -e "$DET" "$f" 2>/dev/null | grep -vi EXAMPLE | grep -qv REDACTED && printf '%s\n' "$f"
  done)"
fi
N=$(printf '%s\n' "$FILES" | grep -c .)
[ "$N" -eq 0 ] && { echo "Токенов в логах не найдено (всё уже вычищено) — чистить нечего."; exit 0; }

# Примерное число совпадений (для информации)
if have rg; then
  TOT=$(rg -oN --no-messages -g '!node_modules' -e "$DET" "${EXIST[@]}" 2>/dev/null | grep -vi EXAMPLE | grep -v REDACTED | grep -c .)
else
  TOT="?"
fi
echo "Файлов с токенами: $N   |   совпадений токенов: ~$TOT"

# ---- DRY-RUN -----------------------------------------------------------------
if [ "$APPLY" -eq 0 ]; then
  echo
  echo "=== DRY-RUN — ни один файл НЕ изменён. Будут отредактированы: ==="
  printf '%s\n' "$FILES" | sed "s#$HOME/#~/#" | head -40
  [ "$N" -gt 40 ] && echo "  … и ещё $((N-40)) файлов"
  echo
  echo "Запусти с  --apply  чтобы заменить токены на [REDACTED] (сначала будет создан бэкап)."
  exit 0
fi

# ---- APPLY -------------------------------------------------------------------
TS="$(date +%Y%m%d-%H%M%S)"
BDIR="$HOME/Desktop/agent-logs-backup-$TS"
echo "1) Бэкап оригиналов в: $BDIR"
COUNT=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  rel="${f#$HOME/}"
  mkdir -p "$BDIR/$(dirname "$rel")"
  cp -p "$f" "$BDIR/$rel" && COUNT=$((COUNT+1))
done <<< "$FILES"
echo "   скопировано файлов: $COUNT"
echo "   ⚠ бэкап содержит ОРИГИНАЛЫ с ключами — храни безопасно или удали после проверки."

echo "2) Замена токенов на [REDACTED] (на месте, префикс-тип сохраняется)…"
CHANGED=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  redact_file "$f" && CHANGED=$((CHANGED+1))
done <<< "$FILES"
echo "   обработано файлов: $CHANGED"

echo "3) Проверка: сколько токенов осталось…"
if have rg; then
  LEFT=$(rg -oN --no-messages -g '!node_modules' -e "$DET" "${EXIST[@]}" 2>/dev/null | grep -vi EXAMPLE | grep -v REDACTED | grep -c .)
  echo "   осталось совпадений: $LEFT (ожидается 0; PEM-ключи и нестандартные форматы чистятся вручную)"
fi
echo
echo "Готово. Оригиналы в $BDIR. История сессий сохранена, значения токенов вычищены."
echo "Напоминание: redaction ≠ ротация. Критичные ключи, что светились, лучше перевыпустить."
