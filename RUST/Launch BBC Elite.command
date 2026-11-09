#!/bin/zsh
cd "$(dirname "$0")"
if [[ -x "./BBC Elite.app/Contents/MacOS/bbc_elite" ]]; then
    exec "./BBC Elite.app/Contents/MacOS/bbc_elite"
elif [[ -x "./target/release/bbc_elite" ]]; then
    exec "./target/release/bbc_elite"
else
    cargo run --release --offline
fi
