#!/bin/zsh -l
cd ~/apps/EclipseTV || exit 1
if ! command -v claude >/dev/null; then echo "Claude Code (claude) not found on PATH"; exit 1; fi
claude --permission-mode acceptEdits "Do docs/plans/2026-12-18-header-plus-camera-web-lag.md"
