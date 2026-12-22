#!/bin/sh
# OpenMower's mower_params.yaml changed for a calibration, its sounds or its mode, run by the updater in a helper
# container of its own image with only the file's folder at /p (no network, no docker): the values asked for and nothing
# else, the rest of the file byte for byte. write: a copy of the file before as <file>.mowbite-<unix> (the newest 2
# kept), the new one written next to it with its owner and mode, renamed over it and read again to see it's what was
# meant. back: the newest copy put back the same way, the file before it kept as .<file>.mowbite-before. undo: that one
# put back. a copy gets its name only once it's compared and synced, and only a whole one is put back. read:
# the values of the paths as the file has them. a path is its keys joined by / (ll/services/x). a value is a number,
# true or false, or a text of letters, digits and _./- (a file's path), and only one of the same kind is changed.
# sound <block> or mode <block>: keys of that block (ll/services/sound, mower_logic) instead of paths, the ones missing
# made (and the block too when it's in another one), its own copies (<file>.mowbite-sound-<unix>,
# .<file>.mowbite-sound-before, the same with mode). back refuses when a copy of another kind is newer
#   calib.sh [<kind> <block>] write <file> <path> <value> [<path> <value> ...]  "ok <path> <old, - when made> <new>" a
#                                                                               line, then "backup <name>"
#   calib.sh [<kind> <block>] back <file>                                       "back <name>"
#   calib.sh [<kind> <block>] undo <file>                                       "undo"
#   calib.sh [<kind> <block>] read <file> <path> [<path> ...]                   "<path> <value>" for each one it has,
#                                                                               "backup <name>" for the newest copy
# "refused <why>" and 1 when it can't: a file it doesn't know how to change safely is left as it is
set -u
cd /p 2> /dev/null || { echo "refused no_folder"; exit 1; }
block=
mine=mowbite
case ${1:-} in
sound | mode)
  block=${2:-}
  printf '%s' "$block" | grep -Eq '^[A-Za-z0-9_]+(/[A-Za-z0-9_]+)*$' || { echo "refused no_block"; exit 1; }
  mine=mowbite-$1
  shift 2
  ;;
esac
what=${1:-}
file=${2:-}
case $file in '' | */* | .*) echo "refused no_file"; exit 1 ;; esac
# (an argument of more lines is none: what's below checks line by line)
for a in "$@"; do
  case $a in *"
"*) echo "refused not_a_line"; exit 1 ;; esac
done
[ -f "$file" ] && [ ! -L "$file" ] || { echo "refused no_file"; exit 1; }
[ "$(wc -c < "$file")" -le 65536 ] || { echo "refused too_big"; exit 1; }
shift 2
new=".$file.mowbite-new"
part=".$file.mowbite-part"

# the file as block mappings, the paths of its keys: "<line> <path> <value>" for each key line with a plain value,
# "<line> <path>" for the others. refused for what makes a value's place unclear (tabs, more than one document, merge
# keys, an anchor or alias on a key line)
keys() {
  awk '
    /^[ ]*#/ || /^[ ]*$/ { next }
    /\t/ { print "refused tabs"; exit 1 }
    /^(---|\.\.\.)/ { if (NR > 1 || $0 !~ /^---[ ]*$/) { print "refused documents"; exit 1 } next }
    /^[ ]*<<[ ]*:/ { print "refused merge_keys"; exit 1 }
    match($0, /^ *[A-Za-z0-9_]+:/) {
      len = RLENGTH
      ind = match($0, /[^ ]/) - 1
      key = substr($0, ind + 1, len - ind - 1)
      rest = substr($0, len + 1)
      while (d > 0 && at[d] >= ind) d--
      at[++d] = ind
      k[d] = key
      p = k[1]
      for (i = 2; i <= d; i++) p = p "/" k[i]
      v = rest
      sub(/^ +/, "", v)
      sub(/ +#.*$/, "", v)
      sub(/ +$/, "", v)
      if (v ~ /^[&*]/) { print "refused anchors " p; exit 1 }
      print NR, p, v
    }
  ' "${1:-$file}"
}
# a copy of $1 as $2: under a name of its own, compared and synced, then renamed. nothing left when it can't
copy() {
  cp -p "$1" "$part" && cmp -s "$1" "$part" && sync && mv -f "$part" "$2" && return 0
  rm -f "$part"
  return 1
}
# a copy fit to be put back: not empty, no NUL in it, its keys to be read
whole() {
  [ -s "$1" ] && [ "$(tr -d '\000' < "$1" | wc -c)" -eq "$(wc -c < "$1")" ] && keys "$1" > /dev/null
}
# $1 in the file's place with the file's owner and mode, compared and synced before it's renamed over it
put() {
  if cp -p "$1" "$new" && chown "$(stat -c '%u:%g' "$file")" "$new" && chmod "$(stat -c '%a' "$file")" "$new" &&
    cmp -s "$1" "$new" && sync && mv -f "$new" "$file"; then
    sync
    return 0
  fi
  rm -f "$new"
  return 1
}

# a path of the file: as asked, with a block a key of it
path_of() {
  if [ -z "$block" ]; then
    echo "$1"
  else
    printf '%s' "$1" | grep -Eq '^[A-Za-z0-9_]+$' && echo "$block/$1"
  fi
}
# the kind of a value: number (none with a zero in front, yaml reads that as octal or a text), bool, text (not a word
# yaml reads as something else), nothing for others. one in the file (old) may be any number, true or false in capitals
# too, a text in quotes too
kind_of() {
  if printf '%s' "$1" | grep -Eq "^-?(0|[1-9][0-9]*)(\.[0-9]+)?\$${2:+|^-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?\$}"; then
    echo number
  elif printf '%s' "$1" | grep -Eq "^(true|false${2:+|True|False|TRUE|FALSE})\$"; then
    echo bool
  elif printf '%s' "$1" | grep -Eq "^[A-Za-z/][A-Za-z0-9_./-]{0,199}\$${2:+|^\"[A-Za-z0-9_./-]*\"\$|^'[A-Za-z0-9_./-]*'\$}" &&
    ! printf '%s' "$1" | grep -Eiq '^(y|n|yes|no|on|off|true|false|null)$'; then
    echo text
  fi
}
# the newest copy of a kind (the names sort by their time), and the time of one (0 for none)
newest() {
  n=
  for f in "$file.$1"-[0-9]*; do [ -e "$f" ] && n=$f; done
  echo "$n"
}
time_of() {
  n=${1##*-}
  case $n in '' | *[!0-9]*) echo 0 ;; *) echo "$n" ;; esac
}
# where the keys missing in the block go: "<line> <indent of the block's name when it's made, else -1> <indent of its
# keys>", after that line. only into a block of keys (nothing after its name, keys or nothing below it), a new block
# only into the one it's in (ll/services), none at the top of the file
place() {
  printf '%s\n' "$k" | awk -v b="$block" '
    function ind(s) { return match(s, /[^ ]/) - 1 }
    # (the indent of the keys below line l, -1 for none, -2 for something else)
    function below(l, i) {
      for (i = l + 1; i <= nl; i++) {
        if (f[i] ~ /^[ ]*(#.*)?$/) continue
        if (ind(f[i]) <= ind(f[l])) return -1
        return (i in key) ? ind(f[i]) : -2
      }
      return -1
    }
    function step(l, up) { return up && ind(f[l]) > ind(f[up]) ? ind(f[l]) - ind(f[up]) : 2 }
    BEGIN { par = b; sub(/\/[^\/]*$/, "", par); top = par; sub(/\/[^\/]*$/, "", top) }
    NR == FNR {
      if ($1 != "") key[$1] = 1
      if ($2 == b) { nb++; bl = $1; bv = NF > 2 }
      if ($2 == par) { np++; pl = $1; pv = NF > 2 }
      if ($2 == top) tl = $1
      next
    }
    { f[FNR] = $0; nl = FNR }
    END {
      if (nb > 1) { print "refused twice " b; exit 1 }
      if (nb == 1) {
        c = below(bl)
        if (bv || c == -2) { print "refused not_a_block " b; exit 1 }
        print bl, -1, (c >= 0 ? c : ind(f[bl]) + step(bl, pl))
        exit 0
      }
      if (np != 1) { print "refused " (np ? "twice " : "missing ") par; exit 1 }
      c = below(pl)
      if (pv || c == -2) { print "refused not_a_block " par; exit 1 }
      if (c < 0) c = ind(f[pl]) + step(pl, tl)
      print pl, c, c + c - ind(f[pl])
    }
  ' - "$file"
}

case $what in
read)
  k=$(keys) || { echo "$k" | tail -n1; exit 1; }
  # (sound: only where it can write)
  if [ -n "$block" ]; then
    at=$(place) || { echo "$at"; exit 1; }
  fi
  for p in "$@"; do
    q=$(path_of "$p") || continue
    # (a value with spaces in quotes whole, e.g. a password for the redaction of logs)
    printf '%s\n' "$k" | awk -v p="$q" -v n="$p" '$2 == p && NF >= 3 { v = $0; sub(/^[^ ]+ [^ ]+ /, "", v); print n, v }'
  done
  last=$(newest "$mine")
  [ -z "$last" ] || echo "backup $last"
  ;;
write)
  [ $# -ge 2 ] && [ $(($# % 2)) -eq 0 ] || { echo "refused no_values"; exit 1; }
  k=$(keys) || { echo "$k" | tail -n1; exit 1; }
  # want: "<line> <new>" for the values changed, adds: "<key> <value>" for the keys made, said: "<path> <old> <new>"
  want=
  adds=
  said=
  while [ $# -ge 2 ]; do
    p=$(path_of "$1") || { echo "refused not_a_key $1"; exit 1; }
    t=$(kind_of "$2")
    [ -n "$t" ] || { echo "refused not_a_value $1"; exit 1; }
    n=$(printf '%s\n' "$k" | awk -v p="$p" '$2 == p' | wc -l)
    if [ "$n" -eq 0 ] && [ -n "$block" ]; then
      adds="$adds $1 $2"
      said="$said $1 - $2"
    else
      [ "$n" -eq 1 ] || { if [ "$n" -eq 0 ]; then echo "refused missing $1"; else echo "refused twice $1"; fi; exit 1; }
      line=$(printf '%s\n' "$k" | awk -v p="$p" '$2 == p { print $1, NF == 3 ? $3 : "" }')
      old=${line#* }
      [ "$(kind_of "$old" old)" = "$t" ] || { echo "refused not_a_${t}_now $1"; exit 1; }
      want="$want ${line%% *} $2"
      said="$said $1 $old $2"
    fi
    shift 2
  done
  # (the lines made: after line $at, the block's name at $head unless it's there, its keys at $ind)
  at=0
  head=-1
  ind=0
  made=0
  if [ -n "$adds" ]; then
    at=$(place) || { echo "$at"; exit 1; }
    # shellcheck disable=SC2086
    set -- $at
    at=$1 head=$2 ind=$3
    # shellcheck disable=SC2086
    set -- $adds
    made=$(($# / 2 + (head >= 0)))
  fi
  # (after the newest copy of any kind, also in the same second or when the clock went back)
  t=$(date +%s)
  for n in "$file".mowbite*-[0-9]*; do
    n=$(time_of "$n")
    [ "$n" -lt "$t" ] || t=$((n + 1))
  done
  back="$file.$mine-$t"
  owner=$(stat -c '%u:%g' "$file") && mode=$(stat -c '%a' "$file") || { echo "refused no_stat"; exit 1; }
  copy "$file" "$back" || { echo "refused no_copy"; exit 1; }
  # only the value of each line asked for, its spaces and its comment kept, and the lines made
  awk -v want="$want" -v at="$at" -v head="$head" -v ind="$ind" -v name="${block##*/}" -v adds="$adds" '
    function sp(n, s) { s = ""; while (n-- > 0) s = s " "; return s }
    BEGIN { n = split(want, w, " "); for (i = 1; i < n; i += 2) to[w[i]] = w[i + 1]; na = split(adds, a, " ") }
    {
      if (NR in to) {
        match($0, /^ *[A-Za-z0-9_]+: */)
        pre = substr($0, 1, RLENGTH)
        rest = substr($0, RLENGTH + 1)
        match(rest, /^[^ #]+/)
        print pre to[NR] substr(rest, RLENGTH + 1)
      } else {
        print
      }
      if (NR == at) {
        if (head >= 0) print sp(head) name ":"
        for (i = 1; i < na; i += 2) print sp(ind) a[i] ": " a[i + 1]
      }
    }
  ' "$file" > "$new" && chown "$owner" "$new" && chmod "$mode" "$new" || {
    rm -f "$new" "$back"
    echo "refused no_write"
    exit 1
  }
  # (a file without a newline at its end keeps it that way)
  if [ -n "$(tail -c1 "$file")" ]; then
    head -c "$(($(wc -c < "$new") - 1))" "$new" > "$new.x" && cat "$new.x" > "$new" && rm -f "$new.x"
  fi
  # the same lines but those asked for and those made, and those with the new value
  if ! awk -v want="$want" -v at="$at" -v made="$made" '
    BEGIN { n = split(want, w, " "); for (i = 1; i < n; i += 2) to[w[i]] = 1 }
    NR == FNR { a[FNR] = $0; na = FNR; next }
    { b[FNR] = $0; nb = FNR }
    END {
      if (na + made != nb) exit 1
      for (j = 1; j <= nb; j++) {
        i = j <= at ? j : j - made
        if ((j > at && j <= at + made) || (i in to)) continue
        if (a[i] != b[j]) exit 1
      }
    }
  ' "$back" "$new"; then
    rm -f "$new" "$back"
    echo "refused check"
    exit 1
  fi
  mv -f "$new" "$file" || { rm -f "$new" "$back"; echo "refused no_rename"; exit 1; }
  sync
  k=$(keys) || { put "$back"; echo "refused check"; exit 1; }
  # shellcheck disable=SC2086
  set -- $said
  while [ $# -ge 3 ]; do
    now=$(printf '%s\n' "$k" | awk -v p="$(path_of "$1")" '$2 == p && NF == 3 { print $3 }')
    [ "$now" = "$3" ] || { put "$back"; echo "refused check $1"; exit 1; }
    shift 3
  done
  # shellcheck disable=SC2086
  printf 'ok %s %s %s\n' $said
  # the newest two copies of this kind, the others' stay
  set -- "$file.$mine"-[0-9]*
  while [ $# -gt 2 ]; do
    rm -f "$1"
    shift
  done
  echo "backup $back"
  ;;
back)
  last=$(newest "$mine")
  [ -n "$last" ] || { echo "refused no_backup"; exit 1; }
  # (the file before it would take another kind's change since along)
  for n in "$file".mowbite*-[0-9]*; do
    [ "$(time_of "$n")" -le "$(time_of "$last")" ] || { echo "refused changed_since"; exit 1; }
  done
  whole "$last" || { echo "refused no_backup"; exit 1; }
  copy "$file" ".$file.$mine-before" && put "$last" || { echo "refused no_write"; exit 1; }
  echo "back $last"
  ;;
undo)
  [ -f ".$file.$mine-before" ] && whole ".$file.$mine-before" || { echo "refused no_backup"; exit 1; }
  put ".$file.$mine-before" || { echo "refused no_write"; exit 1; }
  echo "undo"
  ;;
*)
  echo "refused what"
  exit 1
  ;;
esac
