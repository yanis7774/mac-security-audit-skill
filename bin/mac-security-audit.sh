#!/usr/bin/env bash
# Тонкая обёртка для запуска из корня репозитория.
# Единый источник скрипта — внутри папки скилла (чтобы скилл был самодостаточным
# при копировании в ~/.claude/skills/). Здесь просто проксируем вызов.
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec bash "$DIR/skills/mac-security-audit/mac-security-audit.sh" "$@"
