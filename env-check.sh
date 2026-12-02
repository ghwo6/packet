#!/bin/bash
# 모든 실행 스크립트가 맨 앞에서 불러오는 환경 확인 (source env-check.sh)
# Windows PowerShell에서 'bash'를 치면 Git Bash가 아니라 WSL bash가 실행된다.
# WSL에서는 docker가 없거나, 127.0.0.1 포트와 파일 권한이 달라서 실습이 이상하게 실패한다.

env_fail() {
  echo "실행 환경 문제: $1"
  echo
  echo "  Windows에서는 Git Bash로 실행하세요."
  echo "  - VS Code 터미널 오른쪽 '+' 옆 화살표 -> Git Bash 선택 후: bash $(basename "$0")"
  echo "  - 또는 PowerShell에서:  & \"C:\\Program Files\\Git\\bin\\bash.exe\" $(basename "$0")"
  exit 1
}

if grep -qi microsoft /proc/version 2>/dev/null; then
  env_fail "WSL(Linux) bash에서 실행됐습니다. PowerShell의 'bash'는 WSL을 실행합니다."
fi
command -v docker >/dev/null 2>&1 || env_fail "docker 명령을 찾을 수 없습니다."
docker info >/dev/null 2>&1 || { echo "Docker가 응답하지 않습니다. Docker Desktop을 켜고 다시 실행하세요."; exit 1; }
