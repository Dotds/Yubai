#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if ! xcode-select -p >/dev/null 2>&1; then
    echo '请先运行 xcode-select --install 安装 Apple 命令行开发工具。'
    exit 1
fi
make app
open -R build/余白.app
