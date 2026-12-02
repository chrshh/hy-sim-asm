#!/usr/bin/env bash
# starts the game in this terminal

cd "$(dirname "$0")" || exit 1

# put the terminal back to normal when the game exits (even on ctrl+c)
saved=$(stty -g)
cleanup() {
    stty "$saved"
    printf '\033[0m\033[?25h\n'
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# keys go straight to the game without needing enter, and don't get printed
stty -icanon -echo min 1
java -jar Mars4_5.jar nc game.asm
