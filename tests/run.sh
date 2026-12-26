#!/bin/sh
# Runs the tests, four at a time.
#
#   tests/run.sh                                    only the planner
#   tests/run.sh <wow-ui-source> <Resources>        everything
#   tests/run.sh <wow-ui-source> <Resources> <test>...
#
# The two folders are clones of what the community publishes about the game, both on the branch "forever":
#
#   git clone --depth 1 -b forever https://github.com/Gethe/wow-ui-source
#   git clone --depth 1 -b forever https://github.com/Ketho/BlizzardInterfaceResources    (the folder Resources in it)

if [ "$1" = one ]; then
  # One test: its last line if all is well, or everything it said.
  shift
  if said=$(lua5.1 "$@" 2>&1); then echo "$said" | tail -n 1; else echo "$said"; exit 1; fi
  exit
fi

here=$(dirname "$0")
ui=$1 lists=$2
{
  if [ $# -lt 3 ]; then
    for part in 0 1 2 3; do echo "'$here/planner.lua' 4 $part"; done
  fi
  if [ $# -gt 1 ]; then
    shift 2
    for name in ${*:-$(lua5.1 "$here/ui.lua")}; do echo "'$here/ui.lua' '$ui' '$lists' $name"; done
  fi
} | xargs -P 4 -L 1 sh "$0" one
