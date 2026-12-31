#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p .build
/usr/bin/swiftc -O FlowChrome.swift Generate.swift main.swift -o .build/flow-chrome
