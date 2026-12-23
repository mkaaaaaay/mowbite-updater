#!/bin/sh
# a part's data kept before an update and put back, run by the updater in a helper container of its own image without
# network, the data's folder or volume at /s (read-only, but to put back), a kept copy's folder at /o (to keep) or /b
# (to put back, read-only). a piece is a file in /s by its name, or "." all of it
#   data.sh keep <n> <piece> [<MB>]  <n>.tar of it in /o and <n>.sums, what the tar holds; <n>.schema for . with a
#                              schema file. 3 when there's no such piece, 4 without room in /o for it twice and <MB>
#   data.sh put <n> <piece>    /b/<n>.tar unpacked next to the piece and checked against /b/<n>.sums (a copy cut
#                              short unpacks without a word), moved over it, then read again against them. done
#                              again from the start it ends the same (a stop halfway)
#   data.sh schema <n> <piece> the number in the piece's schema file, 1 without one (the format before it had one)
#   data.sh read <n> <piece>   the piece, a file, as it is. 3 when there's none
#   data.sh swap <n> <piece>   /b/<piece> (an export) moved over the piece with the owner and mode of the one there,
#                              only a file that isn't empty and starts with {
set -u
# (unpacked here first: on the same disk, so it's moved over and not copied)
STAGE=.updater-put
what=${1:-}
n=${2:-}
piece=${3:-}
case $n in '' | *[!0-9]*) echo "data.sh: no number" >&2; exit 1 ;; esac
case $piece in '' | .. | -* | */*) echo "data.sh: no piece" >&2; exit 1 ;; esac
cd /s || exit 1

# each thing in it a line, by name: "<owner>:<group>:<mode> <sha256, - for no file> <name>", a link "link <where to>
# <name>" (tar doesn't give a link its owner back, nothing goes by it). its folder itself not: it isn't replaced
sums() {
  find "$1" | sort | while IFS= read -r f; do
    [ "$f" = . ] && continue
    if [ -L "$f" ]; then
      printf 'link %s %s\n' "$(readlink "$f")" "$f"
      continue
    fi
    if [ -f "$f" ]; then h=$(sha256sum < "$f" | cut -d' ' -f1); else h=-; fi
    printf '%s %s %s\n' "$(stat -c %u:%g:%a "$f")" "$h" "$f"
  done
}
schema() {
  v=$(head -c 20 "$1/schema" 2> /dev/null | tr -d ' \n')
  case $v in '' | *[!0-9]*) echo 1 ;; *) echo "$v" ;; esac
}

case $what in
keep)
  [ -e "$piece" ] || [ -L "$piece" ] || exit 3
  [ "$piece" = . ] || [ ! -d "$piece" ] || { echo "data.sh: a folder only as ." >&2; exit 1; }
  # (the tar and what it holds unpacked, both in /o)
  size=$(du -sk -- "$piece" | cut -f1)
  free=$(df -Pk /o/ | awk 'NR == 2 {print $4}')
  [ -n "$size" ] && [ -n "$free" ] && [ $((size * 2 + ${4:-0} * 1024)) -le "$free" ] || { echo "data.sh: no room for $piece" >&2; exit 4; }
  tar -cf "/o/$n.tar" --numeric-owner --exclude "./$STAGE" -- "$piece" || exit 1
  # (what the tar holds, not the folder again: it may have changed meanwhile)
  k=/o/.k$n
  rm -rf "$k" && mkdir "$k" && tar -xf "/o/$n.tar" -C "$k" --numeric-owner && (cd "$k" && sums "$piece") > "/o/$n.sums" || { rm -rf "$k"; exit 1; }
  rm -rf "$k"
  if [ -d "$piece" ] && [ -f "$piece/schema" ]; then schema "$piece" > "/o/$n.schema" || exit 1; fi
  ;;
put)
  rm -rf "$STAGE" && mkdir "$STAGE" || exit 1
  tar -xf "/b/$n.tar" -C "$STAGE" --numeric-owner || { rm -rf "$STAGE"; exit 1; }
  (cd "$STAGE" && sums "$piece") | cmp -s - "/b/$n.sums" || { rm -rf "$STAGE"; echo "data.sh: the copy of $piece isn't what was kept" >&2; exit 1; }
  if [ "$piece" = . ]; then
    # (all of it: what's there goes, what was kept comes. done again it finds the rest of either)
    for e in * .[!.]* ..?*; do
      [ -e "$e" ] || [ -L "$e" ] || continue
      [ "$e" = "$STAGE" ] || rm -rf "$e" || exit 1
    done
    for e in "$STAGE"/* "$STAGE"/.[!.]* "$STAGE"/..?*; do
      [ -e "$e" ] || [ -L "$e" ] || continue
      mv "$e" . || exit 1
    done
  else
    # (a file renamed over the one there: it's the old one or the new one, never half of it)
    mv "$STAGE/$piece" "$piece" || exit 1
  fi
  rm -rf "$STAGE"
  sync
  sums "$piece" | cmp -s - "/b/$n.sums" || { echo "data.sh: $piece isn't what was kept" >&2; exit 1; }
  ;;
swap)
  [ -f "/b/$piece" ] && [ ! -L "/b/$piece" ] && head -c 64 "/b/$piece" | tr -d ' \t\r\n' | grep -q '^{' || { echo "data.sh: no export of $piece" >&2; exit 1; }
  [ ! -L "$piece" ] && { [ -f "$piece" ] || [ ! -e "$piece" ]; } || { echo "data.sh: $piece isn't a file" >&2; exit 1; }
  if [ -f "$piece" ]; then own=$(stat -c %u:%g "$piece") mode=$(stat -c %a "$piece"); else own=$(stat -c %u:%g .) mode=644; fi
  rm -rf "$STAGE" && mkdir "$STAGE" && cp "/b/$piece" "$STAGE/$piece" && chown "$own" "$STAGE/$piece" && chmod "$mode" "$STAGE/$piece" &&
    mv "$STAGE/$piece" "$piece" || { rm -rf "$STAGE"; exit 1; }
  rm -rf "$STAGE"
  sync
  cmp -s "/b/$piece" "$piece" || { echo "data.sh: $piece isn't the export" >&2; exit 1; }
  ;;
read)
  [ -e "$piece" ] || exit 3
  cat "$piece"
  ;;
schema) schema "$piece" ;;
*) exit 1 ;;
esac
