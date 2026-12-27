#!/bin/sh
# the updater's own steps around data and its own update, without docker, within a minute: docker is a script on files
# (fake/), the mower, the schedule's hold and a restart are functions that say what they were asked. the data kept
# (pieces, rights, the newest two and the one put back, a piece that isn't there, a full disk, a helper that fails),
# put back (checked first, kept first, nothing when it can't), what the format of the data says, going back with it,
# a calibration, the sound settings and the mode in mower_params.yaml (each kind's copies apart, the rest of the file
# as it was),
# by hand from its page, a stop halfway, what a pull by its digest leaves, the rest of a request after its own update,
# its own update seen running and answering for 45 s or put back, and OpenMower updated without a copy (offered or not,
# done, a download that fails and its tries, a version that doesn't run, a stop halfway, a build that fails, all of it
# with OpenMower and the planner waiting for each other as with OM_PLANNER=external), and MowBite OS in OpenMower's place
# (offered or not, there and back, kept or deleted first, given up at each step, on after a stop halfway). in the
# image it's built on, nothing written here. what failed a line, 1 then. test/logic.sh <part>, a name after "if on" below: only
# that one
# (cases change the updater's functions in subshells of their own)
# shellcheck disable=SC2031,SC2329
set -u
cd "$(dirname "$0")/.." || exit 1
if [ "${1:-}" != in ]; then
  img=$(sed -n 's/^FROM \([^ ]*\)$/\1/p' Dockerfile | tail -n1)
  docker image inspect "$img" > /dev/null 2>&1 || docker pull -q "$img" > /dev/null || { echo "no $img"; exit 1; }
  # (a run that hangs ends by itself)
  exec docker run --rm --network none -v "$PWD:/r:ro" --entrypoint timeout "$img" 300 sh /r/test/logic.sh in "${1:-all}"
fi
only=${2:-all}
# one of its parts $1... to run now
on() { case " all $* " in *" $only "*) return 0 ;; esac; return 1; }

# (the updater isn't written for set -u)
set +u
for f in lib.sh updater.sh data.sh self.sh; do ln -sf "/r/$f" "/$f"; done
mkdir -p /fake/bin /fake/c /fake/rows /st /vol
: > /fake/refs
# docker as the updater asks it, on the files in /fake: containers (c/<name>/: image, ref, status, started, mounts as
# "type|source|destination|rw"), images by ref (refs: "<ref> <id> <digest>"), their layers (layers: "<id> <layer>..."),
# a repository's rows for docker images (rows/<repo>), what it was asked (calls), OpenMower's sounds (sounds, legacy:
# without its sound settings). its helpers with data.sh and calib.sh run here, their mounts as links
cat > /fake/bin/docker << 'EOF'
#!/bin/sh
F=/fake
echo "$*" >> $F/calls
# (a daemon that hangs)
[ -e $F/hang ] && sleep 10
# (one that isn't there: an empty line and 1, as docker says it)
c() { [ -d "$F/c/$1" ] || { echo; exit 1; }; cat "$F/c/$1/$2" 2> /dev/null; }
# (a new start each time it's asked)
start() { n=$(($(cat $F/n 2> /dev/null || echo 0) + 1)) && echo $n > $F/n && echo "s$n" > "$F/c/$1/started"; }
# (an image's id short too, without sha256:)
id_of() { awk -v r="$1" '$1 == r || $2 == r || $2 == "sha256:" r {print $2; exit}' $F/refs; }
img() { id_of "$1" | grep . || awk -v i="$1" '$1 == i {print i; exit}' $F/layers 2> /dev/null; }
# (inspect alone takes an image of the name too when there's no such container)
only=
[ "$1" != container ] || { only=1 && shift; }
as_image() { [ -z "$only" ] && grep -q "^$1:latest " $F/refs; }
case $1 in
inspect)
  shift
  [ "$1" = -f ] || { [ -d "$F/c/$1" ] || as_image "$1"; exit; }
  fmt=$2
  shift 2
  for n in "$@"; do
    [ -d "$F/c/$n" ] || { echo && as_image "$n" && continue; exit 1; }
    case $fmt in
    '{{.Image}} {{.Name}}') echo "$(c "$n" image) /$n" ;;
    *Mounts*) c "$n" mounts ;;
    *project.config_files*'|'*) if [ "$n" = pl ]; then echo "proj|/stkpl|/stk/compose.yaml|"; else echo "proj|/stk|/stk/compose.yaml|"; fi ;;
    *compose.service*) echo svc ;;
    *working_dir*) if [ "$n" = pl ]; then echo /stkpl; else echo /stk; fi ;;
    *config_files*) echo /stk/compose.yaml ;;
    *environment_file*) echo ;;
    *compose.project*) echo proj ;;
    '{{.Image}}') c "$n" image ;;
    '{{.Config.Image}}') c "$n" ref ;;
    '{{.State.Status}}') c "$n" status ;;
    *Running*StartedAt*)
      [ -e $F/crashloop ] && start "$n"
      [ "$(c "$n" status)" = running ] && r=true || r=false
      echo "$r $(c "$n" started)"
      ;;
    *StartedAt*) c "$n" started ;;
    esac
  done
  ;;
image)
  shift 2
  case $1 in
  -f)
    case $2 in
    *.Id*RootFS*)
      shift 2
      for i; do grep "^$(img "$i") " $F/layers; done
      ;;
    *)
      i=$(img "$3")
      [ -n "$i" ] || { echo; exit 1; }
      case $2 in
      *RootFS*) grep "^$i " $F/layers | cut -d' ' -f2- ;;
      *RepoTags*) awk -v i="$i" '$2 == i && $1 !~ /@/ {printf "%s ", $1}' $F/refs ;;
      *.Id*) echo "$i" ;;
      *RepoDigests*) awk -v r="$3" '$1 == r || $2 == r {print $3; exit}' $F/refs ;;
      *.Size*) echo 1000 ;;
      esac
      ;;
    esac
    ;;
  # (ls: their sizes as docker lists them, from sizes "<id> <size>", else 1kB. without a tag only with -a, as its cli
  # from 29 on)
  -a | --no-trunc) for i in $(cut -d' ' -f1 $F/layers); do [ "$1" = -a ] || awk -v i="$i" '$2 == i && $1 !~ /@/ {f = 1} END {exit !f}' $F/refs || continue; echo "$i $(awk -v i="$i" '$1 == i {print $2}' $F/sizes 2> /dev/null | grep . || echo 1kB)"; done ;;
  *) [ -n "$(id_of "$1")" ]; exit ;;
  esac
  ;;
run)
  # (firmware onto the board: how each try ends in flash, a line each. 1: stopped in the middle, 2: no board found, 3: all
  # of it sent, but it doesn't run)
  case "$*" in *"--entrypoint python"*) [ "$(cat $F/board)" != none ]; exit ;; *" upload "*)
    for f; do :; done
    echo "flash ${f##*/} om $(cat $F/c/om/status) pl $(cat $F/c/pl/status 2> /dev/null)" >> $F/calls
    rc=$(sed -n 1p $F/flash 2> /dev/null)
    sed -i 1d $F/flash 2> /dev/null
    case ${rc:-0} in
    0) f=${f##*/} && echo "${f%.bin}" > $F/board ;;
    3) echo none > $F/board && echo "Sent SHA256 to board" && exit 0 ;;
    1) echo none > $F/board && echo "Sent SHA256 to board" && exit 4 ;;
    *) echo "No boards found" && exit 2 ;;
    esac
    exit
    ;;
  esac
  # (data.sh or calib.sh in a helper: its mounts linked where it looks)
  while [ $# -gt 0 ] && [ "$1" != /data.sh ] && [ "$1" != /calib.sh ]; do
    case $1 in -v) case $2 in *:/s:*) ln -sfn "${2%%:/s:*}" /s ;; *:/o) ln -sfn "${2%:/o}" /o ;; *:/b:ro) ln -sfn "${2%:/b:ro}" /b ;; *:/p) ln -sfn "${2%:/p}" /p ;; esac ;; esac
    shift
  done
  [ "$1" = /calib.sh ] && shift && exec sh /r/calib.sh "$@"
  shift
  [ "$1" = put ] && echo "putting $(sed -n 's/^data_put //p' /st/status) | $(sed -n 's/^progress //p' /st/status)" >> $F/calls
  [ -e "$F/fail_$1" ] || [ -e "$F/fail_$1_${3:-}" ] && exit 1
  exec sh /data.sh "$@"
  ;;
stop)
  echo "journal $(sed -n 's/^data_put //p' /st/status)" >> $F/calls
  for n; do :; done
  echo exited > "$F/c/$n/status"
  ;;
tag)
  # (a tag moves: the image it named before keeps its others)
  l="$3 $(id_of "$2") $(awk -v r="$2" '$1 == r || $2 == r {print $3; exit}' $F/refs)"
  sed -i "\|^$3 |d" $F/refs
  echo "$l" >> $F/refs
  ;;
rmi)
  case $2 in *@*) for f in $F/rows/*; do sed -i "\| ${2#*@} |d" "$f"; done ;; esac
  [ -s $F/layers ] || exit 0
  # (a tag goes, an image with its last tag or by its id, not while a container runs it or with more tags)
  i=$(img "$2")
  grep -q "^$i " $F/layers || exit 1
  n=$(awk -v i="$i" '$2 == i && $1 !~ /@/' $F/refs | wc -l)
  case $2 in sha256:*) [ "$n" -le 1 ] || exit 1 ;; *) [ "$n" -le 1 ] || { sed -i "\|^$2 |d" $F/refs; exit 0; } ;; esac
  grep -qx "$i" $F/c/*/image 2> /dev/null && exit 1
  sed -i "\| $i |d" $F/refs
  sed -i "\|^$i |d" $F/layers
  ;;
images)
  for f; do :; done
  [ "$f" = --no-trunc ] && { [ -e $F/no_list ] || cut -d' ' -f1 $F/layers 2> /dev/null; exit 0; }
  # (rows without a tag only with -a, as above, with -q their ids alone)
  awk -v o="$2" 'o ~ /^-a/ || $1 != "<none>" {print o ~ /q/ ? $NF : $0}' "$F/rows/$(echo "$f" | tr / _)" 2> /dev/null
  ;;
ps)
  # (by their state)
  s=$(printf '%s\n' "$@" | sed -n 's/^status=//p')
  for n in $(ls $F/c); do [ -z "$s" ] || [ "$(cat "$F/c/$n/status")" = "$s" ] && echo "$n"; done
  ;;
start | restart) [ -d "$F/c/$2" ] && echo running > "$F/c/$2/status" ; exit ;;
rm) rm -r "$F/c/${2:?}" ; exit ;;
rename) mv "$F/c/$2" "$F/c/$3" ;;
exec)
  # (the files of OpenMower's params in sounds, after its sound settings asked for: none with legacy)
  case $* in
  *'ls /opt/open_mower_ros/src/open_mower/params'*)
    case $* in *'rosparam get /ll/services/sound/config_file'*) [ ! -e $F/legacy ] || exit 1 ;; esac
    cat $F/sounds
    exit
    ;;
  # (what OpenMower was started with)
  *' cat /proc/1/environ')
    if [ -e $F/environ ]; then tr '\n' '\0' < $F/environ; else printf 'ROS_DISTRO=noetic\0'; fi
    exit
    ;;
  esac
  [ -e $F/page ] || exit 1
  [ ! -e $F/page_until ] || [ "$(cat $F/clock)" -lt "$(cat $F/page_until)" ] || exit 1
  printf '{"status":{"started":"%s"}}\n' "$(sed -n 's/^started //p' /st/status)"
  ;;
compose)
  # (its service named last, as self.sh starts it)
  for a; do :; done
  [ "$a" = svc ] || exit 1
  [ -e $F/compose_fail ] && exit 1
  # (an up cut short while it makes it anew: no container under its name, there again with the next one)
  [ -e $F/compose_drop ] && { mv $F/c/me $F/c/was; rm $F/compose_drop; exit 1; }
  [ -d $F/c/me ] || mv $F/c/was $F/c/me
  r=$(cat $F/c/me/ref)
  id_of "$r" > $F/c/me/image
  [ -e $F/norestart ] || start me
  echo running > $F/c/me/status
  [ -e $F/starts ] && { sed -i '/^started /d' /st/status; echo "started 1 $(cat $F/c/me/image)" >> /st/status; }
  ;;
esac
exit 0
EOF
# (the sha256 of a new copy, failing when asked)
cat > /fake/bin/sha256sum << 'EOF'
#!/bin/sh
[ "${1:-}" = -- ] && [ -e /fake/fail_sha ] && exit 1
exec busybox sha256sum "$@"
EOF
chmod 755 /fake/bin/sha256sum
# (for self.sh: time goes on only by its sleeps, as /proc/uptime says it. a new version that starts late says so then)
mkdir -p /fake/self
cat > /fake/self/sleep << 'EOF'
#!/bin/sh
t=$(($(cat /fake/clock) + $1))
echo $t > /fake/clock
if [ -e /fake/start_at ] && [ "$t" -ge "$(cat /fake/start_at)" ]; then
  echo "started 1 $(cat /fake/c/me/image)" >> /st/status
  rm /fake/start_at
fi
EOF
cat > /fake/self/cut << 'EOF'
#!/bin/sh
if [ "$*" = "-d. -f1 /proc/uptime" ]; then cat /fake/clock; else exec busybox cut "$@"; fi
EOF
echo 0 > /fake/clock
chmod 755 /fake/bin/docker /fake/self/sleep /fake/self/cut
export PATH="/fake/bin:$PATH" STATE_DIR=/st UPDATER_CONTAINER=me UPDATER_NO_LOOP=1 MOWBITE_CONTAINER=mb OPENMOWER_CONTAINER=om PRUNE=0
fails=0
bad() { echo "logic.sh: $*"; fails=$((fails + 1)); }
box_at() {
  mkdir -p "/fake/c/$1"
  echo "$2" > "/fake/c/$1/image"
  echo "$3" > "/fake/c/$1/ref"
  echo running > "/fake/c/$1/status"
  echo s0 > "/fake/c/$1/started"
  : > "/fake/c/$1/mounts"
}
box_at me sha256:me r/updater:latest
. /updater.sh
# (the time only goes on: each look at it a second later, so no two copies are named alike)
echo 1000 > /fake/now
now() { n=$(($(cat /fake/now) + 1)) && echo "$n" > /fake/now && echo "$n"; }
mower() { cat /fake/mower; }
soon() { [ -s /fake/soon ] && cat /fake/soon; }
om_params() { cat /fake/om_logic 2> /dev/null; }
# mower_logic's params as rosparam gives them: automatic_mode $1, its pause $2, rain_mode $3 (and one of a node below it)
om_set() {
  printf 'automatic_mode: %s\ncu_rain_threshold: -1\nmanual_pause_mowing: %s\nrain_check_seconds: 20\nrain_mode: %s\nsub:\n  automatic_mode: 2\n' "$1" "$2" "$3" > /fake/om_logic
}
hold() { echo "hold $1" >> /fake/calls; [ ! -e /fake/hold_fail ] && held=" own"; }
can_hold() { [ ! -e /fake/hold_fail ]; }
unhold() { echo unhold >> /fake/calls; held=; }
rehold() { :; }
hold_on() { :; }
restart() { echo "restart $1 $2" >> /fake/calls; echo running > "/fake/c/$(box "$1")/status"; [ ! -e /fake/restart_fail ]; }
undo_change() { :; }
backs() { :; }
asked() { :; }
called() { grep -q -- "$1" /fake/calls; }
first() { grep -n -- "$1" /fake/calls | head -n1 | cut -d: -f1; }
# a fresh start for a case: MowBite with its /data, OpenMower with its map and mower_params.yaml, nothing kept
fresh() {
  rm -rf /st/* /st/.[!.]* /vol/* /fake/calls /fake/fail_* /fake/hold_fail /fake/restart_fail /fake/soon /fake/rows/*
  echo 1000 > /fake/now
  om_set 0 false 0
  echo 1 > /fake/mower
  box_at mb sha256:mb r/mowbite:latest
  echo "volume|/vol/mb|/data|true" > /fake/c/mb/mounts
  box_at om sha256:om r/om:edge
  # (the one asked for not first)
  printf 'bind|/vol/params|/data/params|true\nbind|/vol/ros|/data/ros|true\n' > /fake/c/om/mounts
  mkdir -p /vol/mb/stats /vol/ros /vol/params
  echo 1 > /vol/mb/schema
  echo token > /vol/mb/notify.conf
  echo 1 2 3 > /vol/mb/stats/hours
  echo '{"areas":["front"]}' > /vol/ros/map.json
  echo "ll: {}" > /vol/params/mower_params.yaml
  status parts openmower:om:openmower mowbite:mb:image
  : > /fake/calls
}
newest() { data_dirs "$1" | head -n1; }
# (and MowBite's data kept before an update, in $d)
kept_fresh() {
  fresh
  keep_data mowbite update || bad "not kept to begin with"
  d=$kept
}

if on data; then
# --- a calibration put back: the file before it kept, undone to that ---
mkdir -p /p
printf 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\n' > /p/m.yaml
sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m 1200 > /dev/null || bad "calib: not written"
sed -i 's/1200/1300/' /p/m.yaml
[ "$(sh /r/calib.sh back m.yaml | cut -d' ' -f1)" = back ] && grep -q 'ticks_per_m: 1000' /p/m.yaml || bad "calib: not back: $(cat /p/m.yaml)"
[ "$(sh /r/calib.sh undo m.yaml)" = undo ] && grep -q 'ticks_per_m: 1300' /p/m.yaml || bad "calib: the file before back not there again: $(cat /p/m.yaml)"
set -- /p/m.yaml.mowbite-*
[ $# = 1 ] || bad "calib: its copy before back taken as a backup: $*"
rm -rf /p
# (a copy that can't be made whole, cp failing or not: no copy left, nothing written, back has none. the same for the
# file kept before back, and a sync that fails)
mkdir -p /p /fake/half
cat > /fake/half/cp << 'EOC'
#!/bin/sh
for a; do s=${d:-}; d=$a; done
head -c $(($(wc -c < "$s") / 2)) "$s" > "$d"
exit "$(cat /fake/half/rc)"
EOC
printf '#!/bin/sh\nexit 1\n' > /fake/half/sync
chmod 755 /fake/half/cp
YF='ll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\n'
for rc in 1 0; do
  echo $rc > /fake/half/rc
  # shellcheck disable=SC2059
  printf "$YF" > /p/m.yaml
  r=$(PATH=/fake/half:$PATH sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m 1200)
  # shellcheck disable=SC2059
  [ "$r" = "refused no_copy" ] && printf "$YF" | cmp -s - /p/m.yaml && [ "$(find /p -mindepth 1)" = /p/m.yaml ] || bad "calib: half a copy (cp $rc) taken: $r, $(find /p -mindepth 1 | tr '\n' ' ')"
  [ "$(sh /r/calib.sh back m.yaml)" = "refused no_backup" ] || bad "calib: back to half a copy (cp $rc)"
  sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m 1200 > /dev/null
  cp /p/m.yaml /p/m.now
  r=$(PATH=/fake/half:$PATH sh /r/calib.sh back m.yaml)
  [ "$r" = "refused no_write" ] && cmp -s /p/m.yaml /p/m.now && [ ! -e /p/.m.yaml.mowbite-before ] || bad "calib: back with half a copy of the file before (cp $rc): $r, $(tr '\n' ' ' < /p/m.yaml)"
  sh /r/calib.sh back m.yaml > /dev/null
  cp /p/m.yaml /p/m.now
  r=$(PATH=/fake/half:$PATH sh /r/calib.sh undo m.yaml)
  [ "$r" = "refused no_write" ] && cmp -s /p/m.yaml /p/m.now || bad "calib: undo with half a copy (cp $rc): $r, $(tr '\n' ' ' < /p/m.yaml)"
  rm -rf /p/* /p/.[!.]*
done
rm /fake/half/cp
chmod 755 /fake/half/sync
# shellcheck disable=SC2059
printf "$YF" > /p/m.yaml
r=$(PATH=/fake/half:$PATH sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m 1200)
# shellcheck disable=SC2059
[ "$r" = "refused no_copy" ] && printf "$YF" | cmp -s - /p/m.yaml && [ "$(find /p -mindepth 1)" = /p/m.yaml ] || bad "calib: a copy that isn't synced taken: $r, $(find /p -mindepth 1 | tr '\n' ' ')"
# (a copy left empty, with a NUL or not to be read, as a stop or a full disk left it before: not put back)
sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m 1200 > /dev/null
cp /p/m.yaml /p/m.now
set -- /p/m.yaml.mowbite-[0-9]*
for w in '' 'll:\n  a: 1\0\0\n' 'll:\n\tservices: 1\n'; do
  # shellcheck disable=SC2059
  printf "$w" > "$1"
  [ "$(sh /r/calib.sh back m.yaml)" = "refused no_backup" ] && cmp -s /p/m.yaml /p/m.now || bad "calib: back to a copy that isn't whole: $(od -c "$1" | head -n2 | tr '\n' ' ')"
  cp "$1" /p/.m.yaml.mowbite-before
  [ "$(sh /r/calib.sh undo m.yaml)" = "refused no_backup" ] && cmp -s /p/m.yaml /p/m.now || bad "calib: undo to a file that isn't whole: $(od -c "$1" | head -n2 | tr '\n' ' ')"
done
rm -rf /p /fake/half
# (two in the same second and one with the clock gone back: a copy each, the newest the last one written)
mkdir -p /p /fake/clock_back
printf 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\n' > /p/m.yaml
for v in 5000:1100 5000:1200 4000:1300; do
  printf '#!/bin/sh\necho %s\n' "${v%:*}" > /fake/clock_back/date
  chmod 755 /fake/clock_back/date
  PATH=/fake/clock_back:$PATH sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m "${v#*:}" > /dev/null
done
[ "$(PATH=/fake/clock_back:$PATH sh /r/calib.sh back m.yaml | cut -d' ' -f1)" = back ] && grep -q 'ticks_per_m: 1200' /p/m.yaml ||
  bad "calib: not back to the one before the last write: $(grep ticks /p/m.yaml), $(echo /p/*)"
rm -rf /p /fake/clock_back
# a calibration's numbers as yaml reads them too: none with a zero in front (octal or a text there), none longer than
# six digits before and after the point. one like that in the file can still be changed
for v in 'll/services/diff_drive/ticks_per_m 0100' 'll/services/diff_drive/ticks_per_m 0900' 'll/services/diff_drive/ticks_per_m 01000' \
  'xbot_positioning/antenna_offset_x -00.3' 'xbot_positioning/antenna_offset_x 00.3' 'll/services/diff_drive/wheel_distance_m 0.2345678' \
  'll/services/diff_drive/ticks_per_m 1000.0000001' 'll/services/diff_drive/ticks_per_m 1e3'; do
  ! echo "$v" | calib_valid > /dev/null || bad "calib: taken as a number: $v"
done
for v in 'll/services/diff_drive/ticks_per_m 100' 'll/services/diff_drive/ticks_per_m 1000.5' 'xbot_positioning/antenna_offset_x -0.12' \
  'xbot_positioning/antenna_offset_x 0' 'xbot_positioning/antenna_offset_x -0.0' 'll/services/diff_drive/wheel_distance_m 0.361234'; do
  [ "$(echo "$v" | calib_valid)" = "$v" ] || bad "calib: not taken: $v"
done
# a value of more than one line is none, whatever one of its lines looks like
two=$(printf 'edge\nx y')
! valid "$two" "$TAG" || bad "valid: a value of two lines taken"
valid edge "$TAG" || bad "valid: edge not taken"
mkdir -p /p
printf 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\n      wheel_distance_m: 0.3\n' > /p/m.yaml
out=$(sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m "$(printf '5\n7 x')" ll/services/diff_drive/wheel_distance_m 0.4 2>&1)
case $out in refused*) ;; *) bad "calib: a value of two lines not refused: $out" ;; esac
grep -q 'ticks_per_m: 1000' /p/m.yaml && grep -q 'wheel_distance_m: 0.3' /p/m.yaml && [ -z "$(find /p -mindepth 1 ! -name m.yaml)" ] ||
  bad "calib: the file changed with a value of two lines: $(cat /p/m.yaml), $(echo /p/* /p/.[!.]*)"
rm -rf /p
mkdir -p /p
printf 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 0100\n' > /p/m.yaml
for v in 0200 0900 -01 00.5; do
  [ "$(sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m $v)" = "refused not_a_value ll/services/diff_drive/ticks_per_m" ] && grep -q 'ticks_per_m: 0100$' /p/m.yaml ||
    bad "calib: $v written: $(grep ticks /p/m.yaml)"
done
sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m 1200 > /dev/null && grep -q 'ticks_per_m: 1200$' /p/m.yaml || bad "calib: a number with a zero in front can't be changed"
rm -rf /p
# --- the sound settings: true or false and a text, the block made, the rest of the file byte for byte ---
mkdir -p /p
printf '# made-up\nll:\n  board: "YardForce"\n  services:\n    gps:\n      baud_rate: 921600   # its own\nmower_logic:\n  a: 1' > /p/m.yaml
sh /r/calib.sh sound ll/services/sound write m.yaml enabled true volume 60 config_file /opt/x/sounds_de.yaml > /dev/null || bad "sound: not written"
printf '# made-up\nll:\n  board: "YardForce"\n  services:\n    sound:\n      enabled: true\n      volume: 60\n      config_file: /opt/x/sounds_de.yaml\n    gps:\n      baud_rate: 921600   # its own\nmower_logic:\n  a: 1' |
  cmp -s - /p/m.yaml || bad "sound: the block not made as it should: $(cat /p/m.yaml)"
r=$(sh /r/calib.sh sound ll/services/sound write m.yaml enabled false config_file /opt/x/sounds_en.yaml | head -n2 | tr '\n' '|')
[ "$r" = "ok enabled true false|ok config_file /opt/x/sounds_de.yaml /opt/x/sounds_en.yaml|" ] || bad "sound: what it says: $r"
printf '# made-up\nll:\n  board: "YardForce"\n  services:\n    sound:\n      enabled: false\n      volume: 60\n      config_file: /opt/x/sounds_en.yaml\n    gps:\n      baud_rate: 921600   # its own\nmower_logic:\n  a: 1' |
  cmp -s - /p/m.yaml || bad "sound: true or false and the text not changed alone: $(cat /p/m.yaml)"
[ "$(sh /r/calib.sh sound ll/services/sound read m.yaml enabled volume config_file language | head -n3 | tr '\n' '|')" = "enabled false|volume 60|config_file /opt/x/sounds_en.yaml|" ] ||
  bad "sound: not read: $(sh /r/calib.sh sound ll/services/sound read m.yaml enabled volume config_file)"
# (a block there: the key made in it, with its indent; capitals and quotes there taken)
printf 'll:\n    services:\n        sound:\n            enabled: True\n            config_file: "/opt/a.yaml"  # mine\n' > /p/n.yaml
sh /r/calib.sh sound ll/services/sound write n.yaml volume -1 enabled false config_file /opt/b.yaml > /dev/null &&
  printf 'll:\n    services:\n        sound:\n            volume: -1\n            enabled: false\n            config_file: /opt/b.yaml  # mine\n' | cmp -s - /p/n.yaml ||
  bad "sound: not into the block there: $(cat /p/n.yaml)"
# refused, the file as it was and no copy: a path, a value it doesn't take, another kind, a block it can't write into
printf 'll:\n  services:\n    sound:\n      volume: 10\n' > /p/o.yaml
for w in 'gps/baud_rate 1|not_a_key' '../x 1|not_a_key' 'enabled yes|not_a_value' 'enabled True|not_a_value' 'config_file a:b|not_a_value' \
  'config_file a#b|not_a_value' 'volume true|not_a_bool_now'; do
  # shellcheck disable=SC2086
  r=$(sh /r/calib.sh sound ll/services/sound write o.yaml ${w%|*})
  [ $? = 1 ] && [ "${r%% *}" = refused ] && [ "$(echo "$r" | cut -d' ' -f2)" = "${w#*|}" ] || bad "sound: ${w%|*} not refused as ${w#*|}: $r"
done
for f in 'll:\n  services: {}\n|not_a_block' 'll:\n  services:\n    - a\n|not_a_block' 'll:\n  services:\n    sound: {volume: 1}\n|not_a_block' \
  'll:\n  board: x\n|missing' 'll:\n  services:\n    sound:\n    sound:\n|twice'; do
  # shellcheck disable=SC2059
  printf "${f%|*}" > /p/o.yaml
  cp /p/o.yaml /p/o.before
  r=$(sh /r/calib.sh sound ll/services/sound write o.yaml enabled true)
  [ "$(echo "$r" | cut -d' ' -f2)" = "${f#*|}" ] && cmp -s /p/o.yaml /p/o.before || bad "sound: not refused as ${f#*|}: $r, $(tr '\n' ' ' < /p/o.yaml)"
  [ "$(sh /r/calib.sh sound ll/services/sound read o.yaml enabled | cut -d' ' -f1)" = refused ] || bad "sound: read where it can't write: $(tr '\n' ' ' < /p/o.yaml)"
done
set -- /p/o.yaml.mowbite*
[ ! -e "$1" ] || bad "sound: a copy made though refused: $*"
rm -rf /p
# --- a calibration's copies and the sound settings' apart: neither pushes the other's out, each back to its own ---
mkdir -p /p
printf 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\n' > /p/m.yaml
for v in c:1100 s:10 c:1200 s:20 c:1300; do
  case $v in
  c:*) sh /r/calib.sh write m.yaml ll/services/diff_drive/ticks_per_m "${v#c:}" > /dev/null ;;
  s:*) sh /r/calib.sh sound ll/services/sound write m.yaml volume "${v#s:}" > /dev/null ;;
  esac
done
set -- /p/m.yaml.mowbite-[0-9]*
c=$#
set -- /p/m.yaml.mowbite-sound-[0-9]*
[ "$c $#" = "2 2" ] || bad "copies: not two of each kind: $(echo /p/*)"
[ "$(sh /r/calib.sh sound ll/services/sound read m.yaml volume | sed -n 's/^backup .*-//p')" = "${2##*-}" ] || bad "copies: the sound's newest not its own"
cp /p/m.yaml /p/m.now
[ "$(sh /r/calib.sh sound ll/services/sound back m.yaml)" = "refused changed_since" ] && cmp -s /p/m.yaml /p/m.now ||
  bad "copies: sound back over a calibration after it: $(grep -E 'ticks|volume' /p/m.yaml | tr -d '\n')"
sh /r/calib.sh back m.yaml > /dev/null
[ "$(grep -cE 'ticks_per_m: 1200$|volume: 20$' /p/m.yaml)" = 2 ] || bad "copies: calibration not back to its own: $(cat /p/m.yaml)"
sh /r/calib.sh sound ll/services/sound write m.yaml volume 30 > /dev/null
sh /r/calib.sh sound ll/services/sound back m.yaml > /dev/null
[ "$(grep -cE 'ticks_per_m: 1200$|volume: 20$' /p/m.yaml)" = 2 ] || bad "copies: sound not back to its own: $(cat /p/m.yaml)"
sh /r/calib.sh undo m.yaml > /dev/null
[ "$(grep -cE 'ticks_per_m: 1300$|volume: 20$' /p/m.yaml)" = 2 ] || bad "copies: the calibration's file before back not its own: $(cat /p/m.yaml)"
sh /r/calib.sh sound ll/services/sound undo m.yaml > /dev/null
[ "$(grep -cE 'ticks_per_m: 1200$|volume: 30$' /p/m.yaml)" = 2 ] || bad "copies: the sound's file before back not its own: $(cat /p/m.yaml)"
rm -rf /p
# (the mode's as a third kind, all in the same second: each copy after those of all kinds, back of one not over a newer
# one of another)
mkdir -p /p /fake/same_second
printf '#!/bin/sh\necho 5000\n' > /fake/same_second/date
chmod 755 /fake/same_second/date
printf 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\nmower_logic:\n  automatic_mode: 0\n' > /p/m.yaml
kind_run() {
  case $1 in calib) shift ;; sound) shift && set -- sound ll/services/sound "$@" ;; mode) shift && set -- mode mower_logic "$@" ;; esac
  PATH=/fake/same_second:$PATH sh /r/calib.sh "$@"
}
kind_run calib write m.yaml ll/services/diff_drive/ticks_per_m 1100 > /dev/null
kind_run sound write m.yaml volume 10 > /dev/null
for v in 1 2 0; do kind_run mode write m.yaml automatic_mode $v > /dev/null; done
set -- /p/m.yaml.mowbite-*
[ "$*" = "/p/m.yaml.mowbite-5000 /p/m.yaml.mowbite-mode-5003 /p/m.yaml.mowbite-mode-5004 /p/m.yaml.mowbite-sound-5001" ] ||
  bad "copies: with the mode's: $*"
cp /p/m.yaml /p/m.now
for v in calib sound; do
  [ "$(kind_run $v back m.yaml)" = "refused changed_since" ] && cmp -s /p/m.yaml /p/m.now || bad "copies: $v back over a mode after it: $(cat /p/m.yaml)"
done
for v in "calib ll/services/diff_drive/ticks_per_m 1200" "sound volume 20"; do
  # shellcheck disable=SC2086
  set -- $v
  kind_run "$1" write m.yaml "$2" "$3" > /dev/null
  [ "$(kind_run mode back m.yaml)" = "refused changed_since" ] || bad "copies: mode back over a $1 after it"
  [ "$(kind_run "$1" back m.yaml | cut -d' ' -f1)" = back ] && cmp -s /p/m.yaml /p/m.now || bad "copies: $1 after a mode not back: $(cat /p/m.yaml)"
done
rm -rf /p /fake/same_second
# --- the sound settings from its interface to OpenMower started again on them ---
sed 's|^request() {.*|request() { echo "$1" >> /fake/req; plain ok; }|' /r/www/cgi-bin/updater > /fake/cgi
post() { printf '%s' "$2" | REQUEST_METHOD=POST CONTENT_TYPE=application/json QUERY_STRING=$1 CONTENT_LENGTH=${#2} sh /fake/cgi 2> /dev/null | tail -n1; }
PF=/vol/params/mower_params.yaml
sounds() {
  fresh
  printf 'll:\n  services:\n    gps:\n      baud_rate: 921600\n' > $PF
  cp $PF /fake/params
  printf 'openmower_defaults_v2.yaml\nsounds_de.yaml\nsounds_en.yaml\nsounds_pt_BR.yaml\nsounds_EN.yaml\nsounds_de.yaml.bak\n' > /fake/sounds
  rm -f /fake/req /fake/legacy
}
sounds
sound_look
[ "$(get sound_languages)" = "de en pt_BR" ] && [ "$(get sound_values)" = "enabled:- volume:- language:-" ] ||
  bad "sound: offered as $(get sound_languages), $(get sound_values)"
[ "$(post sound "$(printf 'enabled true\nvolume 60\nlanguage de\n')")" = ok ] && [ "$(cat /fake/req)" = "sound enabled true volume 60 language de" ] ||
  bad "sound: the interface didn't take it: $(cat /fake/req 2> /dev/null)"
rm -f /fake/req
for b in 'foo 1' 'volume 101' 'volume -2' 'volume 6.5' 'enabled yes' 'language fr' 'language /opt/x/sounds_de.yaml' 'language ../de' \
  "$(printf 'volume 1\nvolume 2')" 'volume'; do
  [ "$(post sound "$b")" = bad ] || bad "sound: the interface took $b"
done
[ ! -e /fake/req ] || bad "sound: asked for: $(cat /fake/req)"
(
  seen() { :; }
  change sound "enabled true volume 60 language de"
)
[ "$(get sound | cut -d' ' -f1)" = written ] && called '^restart om' && called unhold && [ "$(get sound_values)" = "enabled:true volume:60 language:de" ] ||
  bad "sound: not written: $(get sound), $(get sound_values), $(tr '\n' '|' < /fake/calls)"
grep -q '^      config_file: /opt/open_mower_ros/src/open_mower/params/sounds_de.yaml$' $PF && [ -z "$(get calib_last)" ] ||
  bad "sound: the file: $(cat $PF)"
set -- $PF.mowbite-*
case $* in "$PF.mowbite-sound-"[0-9]*) [ $# = 1 ] ;; *) false ;; esac || bad "sound: its copy: $*"
# OpenMower doesn't answer on it: the file before back, started again on that
cp $PF /fake/params
(
  seen() { [ -e /fake/seen_once ] || { touch /fake/seen_once; return 1; }; }
  change sound "volume 30"
)
rm -f /fake/seen_once
[ "$(get sound | cut -d' ' -f1,3)" = "error not_running" ] && cmp -s $PF /fake/params || bad "sound: not back when OpenMower didn't answer: $(get sound)"
# out of the dock: it waits, nothing written. a language OpenMower hasn't, or none at all, or OpenMower stopped: refused
echo "0 MOWING" > /fake/mower
: > /fake/calls
(change sound "volume 30")
[ "$(get sound | cut -d' ' -f1)" = waiting ] && [ "$(get sound_pending | cut -d' ' -f2-)" = "volume 30" ] && cmp -s $PF /fake/params &&
  ! called restart || bad "sound: out of the dock: $(get sound), $(get sound_pending)"
# (gone on with by itself once docked: not while its restart would end OpenMower's pause on automatic,
# or that can't be read. asked for right then it's written)
echo 1 > /fake/mower
for w in paused automatic params; do
  case $w in paused) om_set 2 true 0 ;; automatic) om_set 0 false 0 ;; *) rm /fake/om_logic ;; esac
  cp /fake/params $PF
  [ $w != automatic ] || printf 'mower_logic:\n  automatic_mode: 2 # by itself\n' >> $PF
  cp $PF /fake/params_now
  : > /fake/calls
  (change sound "volume 30" later)
  [ "$(get sound | cut -d' ' -f1,3)" = "error $w" ] && [ -z "$(get sound_pending)" ] && cmp -s $PF /fake/params_now && ! called restart &&
    called unhold || bad "sound: gone on with ($w): $(get sound), $(get sound_pending)"
done
om_set 2 true 0
(
  seen() { :; }
  change sound "volume 30"
)
[ "$(get sound | cut -d' ' -f1)" = written ] && ! cmp -s $PF /fake/params && called '^restart om' || bad "sound: not written while paused, asked for: $(get sound)"
cp /fake/params $PF
rm -f /fake/params_now
om_set 0 false 0
for w in "language fr|language" "volume 30|no_sound" "volume 30|stopped"; do
  case ${w#*|} in no_sound) : > /fake/legacy ;; stopped) echo exited > /fake/c/om/status ;; esac
  : > /fake/calls
  (change sound "${w%|*}")
  [ "$(get sound | cut -d' ' -f1,3)" = "refused ${w#*|}" ] && [ -z "$(get sound_pending)" ] && cmp -s $PF /fake/params && ! called restart ||
    bad "sound: ${w%|*} not refused as ${w#*|}: $(get sound)"
done
# not offered: OpenMower without its sound settings (below 1.5.0 or in its legacy mode), a file without ll/services
sound_look
[ -z "$(get sound_values)$(get sound_languages)" ] && [ "$(post sound 'volume 30')" = bad ] || bad "sound: offered without them: $(get sound_values)"
sounds
echo "ll: {}" > $PF
sound_look
[ -z "$(get sound_values)$(get sound_languages)" ] || bad "sound: offered for a file it can't write: $(get sound_values)"
# a calibration the same way, its copies its own
sounds
printf 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\n' > $PF
(
  seen() { :; }
  change calib "ll/services/diff_drive/ticks_per_m 1200"
)
[ "$(get calib | cut -d' ' -f1)" = written ] && grep -q 'ticks_per_m: 1200$' $PF && [ "$(get calib_last | cut -d' ' -f2-)" = "ll/services/diff_drive/ticks_per_m 1000 1200" ] &&
  [ -n "$(get calib_backup)" ] || bad "calib: not written: $(get calib), $(get calib_last)"
# --- OpenMower's mode for its next start from its interface into the file: nothing restarted, held or waited for ---
rm -f /fake/req
for v in 0 1 2; do
  [ "$(post mode "$(printf 'automatic_mode %s\n' $v)")" = ok ] || bad "mode: the interface didn't take $v"
done
[ "$(tr '\n' '|' < /fake/req)" = "mode automatic_mode 0|mode automatic_mode 1|mode automatic_mode 2|" ] || bad "mode: asked for: $(cat /fake/req)"
rm -f /fake/req
for b in '' 'automatic_mode' 'automatic_mode 3' 'automatic_mode -1' 'automatic_mode 02' 'automatic_mode 1.0' 'automatic_mode 12' \
  'automatic_mode 1 2' 'automatic_mode true' 'automatic_mode 1 # x' 'rain_mode 1' 'mower_logic/automatic_mode 1' 'xautomatic_mode 1' \
  "$(printf 'automatic_mode 1\nautomatic_mode 2')" "$(printf 'automatic_mode 1\nrain_mode 2')" "$(printf 'rain_mode 2\nautomatic_mode 1')"; do
  [ "$(post mode "$b")" = bad ] || bad "mode: the interface took $b"
done
[ ! -e /fake/req ] || bad "mode: asked for: $(cat /fake/req)"
# (OpenMower with a file $1, as printf takes it, and the mower mowing)
modes() {
  fresh
  echo "0 MOWING" > /fake/mower
  # shellcheck disable=SC2059
  printf "$1" > $PF
  cp $PF /fake/params
}
MF='# made-up\nll:\n  services:\n    ntrip:\n      password: hush\nmower_logic:\n  rain_mode: 2\n  automatic_mode: 0   # by hand\n  sub:\n    automatic_mode: 1\nx: 1'
# nothing asked of OpenMower or the schedule, and of the file's text only the one value in the status and the log
aside() { ! called '^restart\|hold\|^stop\|^compose' && ! grep -q hush /st/status /st/log 2> /dev/null; }
modes "$MF"
mode_change 2
[ "$(get mode | cut -d' ' -f1)" = written ] && [ "$(get mode_value)" = 2 ] && aside || bad "mode: not written: $(get mode), $(get mode_value), $(tr '\n' '|' < /fake/calls)"
sed 's/^  automatic_mode: 0 /  automatic_mode: 2 /' /fake/params | cmp -s - $PF && ! cmp -s $PF /fake/params || bad "mode: not that line alone: $(cat $PF)"
set -- $PF.mowbite-*
case $* in "$PF.mowbite-mode-"[0-9]*) [ $# = 1 ] && cmp -s "$1" /fake/params ;; *) false ;; esac || bad "mode: its copy: $*"
grep -q 'mode: automatic_mode 0 -> 2 in mower_params.yaml$' /st/log || bad "mode: its log: $(cat /st/log)"
# there already: nothing written
modes "$MF"
mode_change 0
set -- $PF.mowbite-*
[ "$(get mode | cut -d' ' -f1)" = same ] && [ "$(get mode_value)" = 0 ] && cmp -s $PF /fake/params && [ ! -e "$1" ] && ! called ' write ' && aside ||
  bad "mode: written though it's there: $(get mode), $*"
# the key missing: made in its block with its indent, also in one without keys at the end of a file without a newline
modes 'mower_logic:\n    # its own\n    rain_mode: 2\nx: 1\n'
mode_change 1
[ "$(get mode | cut -d' ' -f1)" = written ] && [ "$(get mode_value)" = 1 ] &&
  printf 'mower_logic:\n    automatic_mode: 1\n    # its own\n    rain_mode: 2\nx: 1\n' | cmp -s - $PF || bad "mode: the key not made: $(get mode), $(cat $PF)"
modes 'x: 1\nmower_logic:'
mode_change 2
[ "$(get mode_value)" = 2 ] && printf 'x: 1\nmower_logic:\n  automatic_mode: 2' | cmp -s - $PF || bad "mode: the key not made in an empty block: $(get mode), $(cat $PF)"
# refused, the file as it was and no copy: "<why> <what the file has then>|<the file>"
for w in 'stopped 0' 'os_host 0' 'no_params -' 'readonly -' 'no_file -' 'missing_mower_logic none|ll:\n  automatic_mode: 1\n' \
  'not_a_block_mower_logic none|mower_logic: {}\n' 'not_a_number_now_automatic_mode other|mower_logic:\n  automatic_mode: true\n' \
  'twice_automatic_mode other|mower_logic:\n  automatic_mode: 1\n  automatic_mode: 2\n' 'tabs -|mower_logic:\n\tautomatic_mode: 1\n'; do
  case $w in *'|'*) modes "${w#*|}" ;; *) modes "$MF" ;; esac
  w=${w%%|*}
  why=${w% *}
  case $why in
  stopped) echo exited > /fake/c/om/status ;;
  no_params) sed -i '/params/d' /fake/c/om/mounts ;;
  readonly) sed -i '/params/s/true$/false/' /fake/c/om/mounts && why=no_params ;;
  no_file) rm $PF ;;
  esac
  (
    [ "$why" != os_host ] || os_host() { :; }
    mode_change 2
  )
  set -- $PF.mowbite-*
  [ "$(get mode | cut -d' ' -f1,3-)" = "refused $why" ] && [ "$(get mode_value)" = "${w#* }" ] && [ ! -e "$1" ] && aside &&
    { [ "$why" = no_file ] || cmp -s $PF /fake/params; } || bad "mode: not refused as $w: $(get mode), $(get mode_value)"
done
# what the file has, as its status says it
for w in '0|0' '1|1  # x' '2|2' 'other|3' 'other|2.0' 'other|"2"' 'other|auto'; do
  modes "mower_logic:\n  automatic_mode: ${w#*|}\n"
  mode_look
  [ "$(get mode_value)" = "${w%%|*}" ] || bad "mode: ${w#*|} said as $(get mode_value)"
done
modes 'mower_logic:\n  rain_mode: 2\nautomatic_mode: 1\n'
mode_look
[ "$(get mode_value)" = none ] || bad "mode: one that isn't mower_logic's said: $(get mode_value)"
# (read again only once it's MODE_EVERY old)
(
  up() { echo "$t"; }
  t=5000
  mode_look
  t=5599
  ! mode_due || bad "mode: read again after 599 s"
  t=5600
  mode_due || bad "mode: not read again after 600 s"
  exit "$fails"
) || fails=$?
# a calibration after it, taken or not: the value said anew. one's back not over a mode after it, that stays
for w in written error; do
  modes 'll:\n  services:\n    diff_drive:\n      ticks_per_m: 1000\nmower_logic:\n  automatic_mode: 1\n'
  echo 1 > /fake/mower
  (
    seen() { [ "$w" = written ]; }
    change calib "ll/services/diff_drive/ticks_per_m 1200"
  )
  [ "$(get calib | cut -d' ' -f1)" = $w ] && [ "$(get mode_value)" = 1 ] || bad "mode: not said after a calibration ($w): $(get calib), $(get mode_value)"
done
(
  seen() { :; }
  change calib "ll/services/diff_drive/ticks_per_m 1200"
  mode_change 2
  : > /fake/calls
  change calib back
)
[ "$(get calib | cut -d' ' -f1,3)" = "refused changed_since" ] && [ "$(grep -cE 'ticks_per_m: 1200$|automatic_mode: 2$' $PF)" = 2 ] && ! called '^restart' ||
  bad "mode: a calibration's back over it: $(get calib), $(cat $PF)"
rm -f /fake/params /fake/sounds /fake/req /fake/legacy
# --- a stack's file changed: noted before it's in place, a stop in between leaves it as it was ---
mkdir -p /cf
printf 'VERSION="edge"\n' > /cf/.env
(
  mv() { [ "$2" = /cf/.env ] && exit 3; command mv "$@"; }
  change_file cfx /cf/.env 's/edge/latest/'
)
[ "$(cat /cf/.env)" = 'VERSION="edge"' ] && [ "$(get changed_cfx | cut -d' ' -f2)" = "$(printf 'VERSION="latest"\n' | md5sum | cut -d' ' -f1)" ] ||
  bad "change_file: a stop before it's in place: $(cat /cf/.env), $(get changed_cfx)"
status changed_cfx
change_file cfx /cf/.env 's/edge/latest/' && [ "$(cat /cf/.env)" = 'VERSION="latest"' ] && [ -n "$(get changed_cfx)" ] || bad "change_file: not changed"
status changed_cfx
rm -rf /cf
# --- two writing the status at once: nothing lost ---
i=0
while [ $i -lt 40 ]; do
  status "wa$i" x &
  status "wb$i" y
  i=$((i + 1))
done
wait
[ "$(grep -c '^w[ab][0-9]* ' "$STATUS")" = 80 ] || bad "status: lines lost by two writing at once: $(grep -c '^w[ab][0-9]* ' "$STATUS") of 80"
sed -i '/^w[ab][0-9]* /d' "$STATUS"
# --- the log as the page shows it: access out ---
r=$(printf 'a http://u:pw@h/x username: bob password: "p w" s3cr\n' | redact s3cr)
[ "$r" = 'a http://***:***@h/x username: *** password: "***" ***' ] || bad "redact: $r"
mkdir -p "$STATE"
echo "2026-01-01 00:00:00 build: password=abc" >> "$LOG"
r=$(REQUEST_METHOD=GET QUERY_STRING='' sh /r/www/cgi-bin/updater 2> /dev/null)
! printf '%s' "$r" | grep -q "password=abc" || bad "redact: the log goes out as it is"
printf '%s' "$r" | grep -q "password=\*\*\*" || bad "redact: the log not there"
fresh
keep_data mowbite update || bad "MowBite's data not kept"
d=$(newest mowbite)
[ -n "$d" ] && [ "$kept" = "$d" ] || bad "what it kept isn't said: $kept"
[ "$(stat -c %a /st/data) $(stat -c %a "$d") $(cat "$d/why") $(cat "$d/what")" = "700 700 update 1 /vol/mb|." ] || bad "kept: $(ls -la "$d")"
(cd "$d" && sha256sum -c -s sha256) && [ "$(cat "$d/1.schema")" = 1 ] || bad "its sha256 or schema"
keep_data openmower update && d=$(newest openmower) && [ "$(cat "$d/what" | tr '\n' ' ')" = "1 /vol/ros|map.json 2 /vol/params|mower_params.yaml " ] ||
  bad "OpenMower's two pieces: $(cat "$d/what" 2> /dev/null)"
rm /vol/ros/map.json
keep_data openmower update && d=$(newest openmower) && [ "$(cat "$d/what")" = "2 /vol/params|mower_params.yaml" ] || bad "a map not there: $(cat "$d/what")"
rm /vol/params/mower_params.yaml
n=$(data_dirs openmower | wc -l)
keep_data openmower update && [ -z "$kept" ] && [ "$(data_dirs openmower | wc -l)" = "$n" ] || bad "nothing there, but a copy made"
[ -z "$(ls -d /st/data/*.new 2> /dev/null)" ] || bad "nothing there, but its folder half written stays"
fresh
keep_data plain update && [ -z "$kept" ] && [ ! -e /st/data ] || bad "a part without data: $? $kept"
fresh
rm -rf /st/data && : > /st/data
keep_data mowbite update 2> /dev/null && bad "kept where its folder can't be made"
fresh
: > /fake/fail_keep_map.json
keep_data openmower update && bad "the first of two pieces failed, but kept"
[ -z "$(ls /st/data 2> /dev/null)" ] || bad "the first piece failed, left: $(ls /st/data)"
fresh
: > /fake/fail_sha
keep_data mowbite update && bad "kept without its sha256"
[ -z "$(ls /st/data 2> /dev/null)" ] || bad "without its sha256, left: $(ls /st/data)"
rm /fake/fail_sha
fresh
(
  # (two copies within the same second: the second waits for the next)
  echo 5000 > /fake/now
  now() { cat /fake/now; }
  sleep() { echo $(($(cat /fake/now) + $1)) > /fake/now; }
  keep_data mowbite update && a=$kept && keep_data mowbite update && [ "$kept" != "$a" ] && [ -d "$a" ] && [ -d "$kept" ]
) || bad "two copies in the same second: under one name"
fresh
keep_data mowbite update && a=$kept && keep_data mowbite update && b=$kept && keep_data mowbite update && c=$kept
[ "$(data_dirs mowbite | tr '\n' ' ')" = "$c $b " ] || bad "not the newest two: $(data_dirs mowbite | tr '\n' ' ')"
keep_data mowbite put "$b" && keep_data mowbite put "$b" && [ "$(data_dirs mowbite | tr '\n' ' ')" = "$kept $(data_dirs mowbite | sed -n 2p) $b " ] &&
  [ "$(data_dirs mowbite | wc -l)" = 3 ] || bad "the one to put back went: $(data_dirs mowbite | tr '\n' ' ')"
[ "$(data_dirs mowbite update | tr '\n' ' ')" = "$b " ] && [ "$(data_dirs mowbite put | wc -l)" = 2 ] || bad "by why: $(data_dirs mowbite update)"
fresh
mkdir -p /st/data/mowbite-5.new /st/data/openmower-5.new
keep_data mowbite update
[ ! -e /st/data/mowbite-5.new ] && [ -e /st/data/openmower-5.new ] || bad "a copy half written of its own stays, or another's went"
fresh
: > /fake/fail_keep_mower_params.yaml
keep_data openmower update && bad "a helper that failed, but kept"
[ -z "$(ls /st/data 2> /dev/null)" ] || bad "left of it: $(ls /st/data)"
rm /fake/fail_keep_mower_params.yaml
(free_mb() { echo 99; }; keep_data mowbite update) && bad "kept with less than 100 MB free"
[ -z "$(ls /st/data 2> /dev/null)" ] && grep -q "not enough room to keep" /st/log || bad "no room: $(ls /st/data)"
(free_mb() { echo 100; }; keep_data mowbite update) || bad "not kept with 100 MB free"
# (the clock gone back: a new copy and a new rollback tag still after the ones there)
fresh
mkdir -p /st/data/mowbite-5000 /st/data/mowbite-4000
keep_data mowbite update
[ "$kept" = /st/data/mowbite-5001 ] && [ -d "$kept" ] && [ "$(newest mowbite)" = "$kept" ] || bad "clock back: kept as $kept, the newest $(newest mowbite)"
printf 'rb-mowbite-5000-abcdefgh sha256:x\nrb-4000-abcdefgh sha256:y\n' > /fake/rows/r_mowbite
t=$(keep_back r/mowbite sha256:mb mowbite)
[ "$t" = r/mowbite:rb-mowbite-5001-mb ] || bad "clock back: rollback tag $t"
fresh
(ROOM_DATA=99999999; free_mb() { echo 999999999; }; keep_data mowbite update) && bad "kept without room for its data twice and the spare"
[ -z "$(ls /st/data 2> /dev/null)" ] && grep -q "not enough room to keep \." /st/log || bad "no room for its data: $(ls /st/data)"

# --- put back ---
kept_fresh
before=$(cd /vol/mb && find . -type f | sort | xargs cat)
echo 2 > /vol/mb/schema && echo other > /vol/mb/notify.conf && rm -r /vol/mb/stats && echo new > /vol/mb/junk
put_data mowbite "$d" || bad "not put back"
[ "$(cd /vol/mb && find . -type f | sort | xargs cat)" = "$before" ] || bad "put back, but not as it was"
called "^stop mb" && grep -A1 "^stop mb" /fake/calls | grep -q "^journal mowbite $d" || bad "not stopped, or before what it does was noted"
grep -q "^putting mowbite $d /st/data/mowbite-[0-9]* | mowbite data " /fake/calls || bad "while it puts back: $(grep '^putting' /fake/calls)"
[ -z "$(get data_put)" ] || bad "what it did still noted: $(get data_put)"
k=$(data_dirs mowbite put | head -n1)
[ -n "$k" ] && [ "$(tar -xOf "$k/1.tar" ./notify.conf)" = other ] && [ -d "$d" ] || bad "what it had not kept first, or the copy put back gone"
called "^restart" && bad "started again in put_data"
kept_fresh
echo x >> "$d/1.tar"
echo other > /vol/mb/notify.conf
put_data mowbite "$d" && bad "a changed copy put back"
[ "$(cat /vol/mb/notify.conf)" = other ] && ! called "^stop" && [ -z "$(data_dirs mowbite put)" ] || bad "a changed copy: something changed"
kept_fresh
echo "volume|/vol/other|/data|true" > /fake/c/mb/mounts
put_data mowbite "$d" && bad "put back where it isn't mounted any more"
! called "^stop" || bad "stopped for a mount that went"
kept_fresh
(free_mb() { echo 50; }; put_data mowbite "$d") && bad "put back without room"
! called "^stop" || bad "stopped without room"
kept_fresh
echo other > /vol/mb/notify.conf
(keep_data() { return 1; }; put_data mowbite "$d") && bad "put back without keeping what it had"
[ "$(cat /vol/mb/notify.conf)" = other ] && [ -z "$(get data_put)" ] || bad "what it had not kept: something changed"
kept_fresh
: > /fake/fail_put
put_data mowbite "$d" && bad "a helper that failed to put it back, said done"
[ -z "$(get data_put)" ] && grep -q "couldn't all be put back" /st/log || bad "a failed putting back: $(get data_put)"

# --- the format of its data ---
kept_fresh
[ -z "$(newer_data mowbite)" ] || bad "the same schema taken for a higher one"
echo 2 > /vol/mb/schema
[ "$(newer_data mowbite)" = "$d" ] || bad "a higher schema not seen"
keep_data mowbite put
[ "$(newer_data mowbite)" = "$d" ] || bad "a copy before putting back taken for the one before the update"
echo x > /vol/mb/schema
[ -z "$(newer_data mowbite)" ] || bad "a schema that isn't a number taken for higher"
echo 0 > /vol/mb/schema
[ -z "$(newer_data mowbite)" ] || bad "a lower schema taken for higher"
fresh
rm /vol/mb/schema
keep_data mowbite update
echo 2 > /vol/mb/schema
[ -z "$(newer_data mowbite)" ] || bad "no schema kept, but going back with its data"
fresh
[ -z "$(newer_data mowbite)" ] || bad "nothing kept, but something to go back to"
kept_fresh
echo 2 > /vol/mb/schema
keep_data mowbite update
[ -z "$(newer_data mowbite)" ] || bad "the copy before the last update isn't the one that counts"

# --- going back by itself ---
kept_fresh
echo 2 > /vol/mb/schema && echo other > /vol/mb/notify.conf
status pending_mowbite rb-1 r/mowbite:latest sha256:new
go_back mowbite rb-1 r/mowbite:latest sha256:new
[ "$(get mowbite)" = "rolled_back data" ] && [ "$(cat /vol/mb/notify.conf)" = token ] && [ "$(cat /vol/mb/schema)" = 1 ] ||
  bad "a higher schema: $(get mowbite), $(cat /vol/mb/notify.conf)"
[ "$(grep -n "^restart mowbite" /fake/calls | cut -d: -f1)" -gt "$(grep -n "^stop mb" /fake/calls | cut -d: -f1)" ] || bad "started before its data was back"
[ -z "$(get pending_mowbite)" ] && [ "$(get mowbite_failed)" = sha256:new ] || bad "pending $(get pending_mowbite), left out $(get mowbite_failed)"
kept_fresh
echo other > /vol/mb/notify.conf
go_back mowbite rb-1 r/mowbite:latest sha256:new
[ "$(get mowbite)" = rolled_back ] && [ "$(cat /vol/mb/notify.conf)" = other ] && ! called "^stop" || bad "the same schema: $(get mowbite)"
kept_fresh
echo 2 > /vol/mb/schema && echo x >> "$kept/1.tar"
go_back mowbite rb-1 r/mowbite:latest sha256:new
[ "$(get mowbite)" = "error data_put" ] && called "^restart mowbite" || bad "its data not back: $(get mowbite)"
fresh
go_back mowbite rb-1 r/mowbite:latest sha256:new
[ "$(get mowbite)" = rolled_back ] && ! called "^stop" || bad "nothing kept: $(get mowbite)"
fresh
: > /fake/restart_fail
go_back mowbite rb-1 r/mowbite:latest sha256:new
[ "$(get mowbite)" = "error rollback" ] || bad "not started again: $(get mowbite)"
# (no broker and OpenMower's container there but not running, as with its legacy image's broker in it and a version
# that ends at once: nothing drives the mower, back. not while it runs or docker doesn't say)
for s in exited restarting created dead running paused none; do
  fresh
  : > /fake/mower
  if [ $s = none ]; then rm -rf /fake/c/om; else echo $s > /fake/c/om/status; fi
  go_back openmower rb-1 r/om:edge sha256:new
  case $s in
  running | paused | none) [ "$(get openmower)" = unconfirmed ] && ! called "^restart" || bad "back without a broker, OpenMower's container $s: $(get openmower)" ;;
  *) [ "$(get openmower)" = rolled_back ] && called "^restart openmower" || bad "not back without a broker, OpenMower's container $s: $(get openmower)" ;;
  esac
done

# --- by hand ---
fresh
put_by_hand mowbite 77
[ "$(get mowbite)" = "error no_data" ] && ! called "^hold" || bad "a copy it doesn't have: $(get mowbite)"
keep_data mowbite update
t=${kept##*-}
echo 1777 > /fake/soon
put_by_hand mowbite "$t"
[ "$(get mowbite)" = "error schedule 1777" ] && ! called "^hold" || bad "before the schedule: $(get mowbite)"
rm /fake/soon
: > /fake/hold_fail
put_by_hand mowbite "$t"
[ "$(get mowbite)" = "error hold" ] && ! called "^stop" || bad "without the hold: $(get mowbite)"
rm /fake/hold_fail
echo "0 MOWING" > /fake/mower
: > /fake/calls
put_by_hand mowbite "$t"
[ "$(get mowbite)" = "error not_docked" ] && called "^unhold" && ! called "^stop" || bad "out of the dock: $(get mowbite)"
echo 1 > /fake/mower
echo other > /vol/mb/notify.conf
: > /fake/calls
put_by_hand mowbite "$t"
[ "$(get mowbite | cut -d' ' -f1,3)" = "data_back $t" ] && [ "$(cat /vol/mb/notify.conf)" = token ] && called "^restart mowbite" && called "^unhold" ||
  bad "by hand: $(get mowbite)"
! grep -q "doesn't answer" /st/log || bad "it answered, but the log says it doesn't"
echo exited > /fake/c/mb/status
: > /fake/calls
put_by_hand mowbite "$t"
[ "$(get mowbite | cut -d' ' -f1)" = data_back ] && ! called "^restart" || bad "a stopped part started after its data was put back"
echo running > /fake/c/mb/status
: > /fake/fail_put
: > /fake/calls
put_by_hand mowbite "$t"
[ "$(get mowbite)" = "error data_put" ] && called "^restart mowbite" || bad "stopped and then failed: not started again"
rm /fake/fail_put
echo x >> "/st/data/mowbite-$t/1.tar"
: > /fake/calls
put_by_hand mowbite "$t"
[ "$(get mowbite)" = "error data_put" ] && ! called "^restart" && called "^unhold" || bad "a changed copy by hand: $(get mowbite)"

# --- another tag its compose file can't take: nothing downloaded ---
fresh
(
  MANUAL=1
  channel() { echo beta; }
  image_target() { echo r/mowbite:next; }
  remote_digest() { echo sha256:new; }
  layers() { :; }
  need_mb() { echo 1; }
  free_mb() { echo 99999; }
  with_progress() { echo "pull $*" >> /fake/calls; }
  update_image mowbite
)
[ "$(get mowbite)" = "error compose" ] && ! called "^pull" && ! called "^tag" || bad "a compose file that can't take it: $(get mowbite)"

# --- a version left out by its id only: its digest too once it's downloaded, said so after the next look ---
fresh
(
  MANUAL=1
  ref_of() { echo r/mowbite:beta; }
  image_target() { echo r/mowbite:beta; }
  remote_digest() { echo sha256:dnew; }
  known_as() { echo r/mowbite@sha256:dold; }
  digests_in() { echo sha256:dnew; }
  layers() { :; }
  need_mb() { echo 1; }
  free_mb() { echo 99999; }
  keep_back() { echo r/mowbite:rb; }
  undo_back() { :; }
  id_of() { echo sha256:left; }
  with_progress() { echo "pull $*" >> /fake/calls; }
  check_image() { available "$1" mb r/mowbite:beta; }
  built_here() { return 1; }
  made_here() { :; }
  status mowbite_failed sha256:left
  update_image mowbite
  check_part mowbite
  echo "$(get mowbite), $(get mowbite_available | cut -d' ' -f1), $(get mowbite_failed)" > /fake/said
  update_image mowbite
)
[ "$(cat /fake/said)" = "skipped_failed, failed, sha256:left sha256:dnew" ] && [ "$(grep -c '^pull' /fake/calls)" = 1 ] ||
  bad "left out by its id only: $(cat /fake/said), $(grep -c '^pull' /fake/calls) downloads"
rm -f /fake/said

# --- one updater on a docker: a second one waits for the first ---
(exec 9>> /.mowbite-updater.lock && flock 9 && sleep 3) &
sleep 1
(one_only && log "second on")
wait
grep -q "this one waits" /st/log && [ "$(grep -n "second on\|is gone" /st/log | cut -d: -f2- | cut -d' ' -f3- | tr '\n' '|')" = "the other updater is gone, this one goes on|second on|" ] ||
  bad "a second updater: $(tail -n 3 /st/log)"
(one_only && log "alone on")
grep -q "alone on" /st/log && [ "$(grep -c "this one waits" /st/log)" = 1 ] || bad "one updater alone waited"
rm -f /.mowbite-updater.lock

# --- docker that hangs, an up cut short while compose makes it anew ---
: > /fake/hang
t0=$(date +%s)
(T_UP=1; docker stop mb) 2> /dev/null
rc=$?
t1=$(date +%s)
rm /fake/hang
[ $rc != 0 ] && [ $((t1 - t0)) -lt 5 ] || bad "a docker that hangs: $rc after $((t1 - t0)) s"
fresh
(
  compose() { mv /fake/c/mb /fake/c/0123456789ab_mb && echo created > /fake/c/0123456789ab_mb/status; return 1; }
  start_part mowbite
) && bad "started though compose failed"
[ -d /fake/c/mb ] && [ ! -e /fake/c/0123456789ab_mb ] && grep -q "found as 0123456789ab_mb" /st/log && [ -z "$(get stopping)" ] || bad "an up cut short: $(ls /fake/c)"

# --- back to the version before by hand: the one it leaves noted before the restart, the note as it was when it fails ---
# (a restart that says what was noted when it came)
noted_restart() { echo "restart $1 $(get "$1_failed")" >> /fake/calls; [ ! -e /fake/restart_fail ]; }
img_back() { (newest_back() { echo rb-mowbite-1; }; restart() { noted_restart "$@"; }; back_image mowbite); }
fresh
img_back
called "^restart mowbite sha256:mb" && [ "$(get mowbite | cut -d' ' -f1)" = back ] && [ -n "$(get mowbite_running)" ] || bad "back by hand: not noted before the restart: $(grep ^restart /fake/calls)"
fresh
status mowbite_failed sha256:old
: > /fake/restart_fail
img_back
called "^restart mowbite sha256:mb" && [ "$(get mowbite_failed)" = sha256:old ] || bad "back by hand that failed: $(get mowbite_failed)"
# (OpenMower: its version before from the registry, not in the 30 minutes before the schedule)
om_back() {
  (
    in_registry() { :; }
    layers() { :; }
    need_mb() { echo 1; }
    free_mb() { echo 99999; }
    with_progress() { :; }
    rebuild_on_om() { :; }
    restart() { noted_restart "$@"; }
    om_fw_differs() { [ "$1" = "$(cat /fake/differs 2> /dev/null)" ]; }
    back_openmower
  )
}
fresh
status openmower_prev r/om@sha256:p
echo 1777 > /fake/soon
om_back
[ "$(get openmower)" = "error schedule 1777" ] && ! called "^restart" && ! called "^hold" || bad "OpenMower back before the schedule: $(get openmower)"
rm /fake/soon
status openmower_needs sha256:new sha256:ran no
echo r/om@sha256:p > /fake/differs
om_back
[ "$(get openmower)" = "error firmware back" ] && ! called "^restart" || bad "OpenMower back to one for other firmware: $(get openmower)"
[ "$(get openmower_needs)" = "sha256:new sha256:ran no" ] || bad "its way back changed what's known of the new version: $(get openmower_needs)"
rm /fake/differs
status openmower_needs
om_back
called "^restart openmower sha256:om" && [ "$(get openmower | cut -d' ' -f1)" = back ] && [ -n "$(get openmower_running)" ] || bad "OpenMower back: not noted before the restart: $(grep ^restart /fake/calls)"
fresh
status openmower_prev r/om@sha256:p
: > /fake/restart_fail
om_back
[ -z "$(get openmower_failed)" ] && called "^restart openmower sha256:om" || bad "OpenMower back that failed: $(get openmower_failed)"

# --- stopped halfway ---
kept_fresh
keep_data mowbite put "$d"
echo other > /vol/mb/notify.conf && mkdir /vol/mb/.updater-put && echo half > /vol/mb/.updater-put/x
echo exited > /fake/c/mb/status
status data_put mowbite "$d" "$kept"
: > /fake/calls
recover
[ "$(cat /vol/mb/notify.conf)" = token ] && [ ! -e /vol/mb/.updater-put ] && [ -z "$(get data_put)" ] && called "^restart mowbite" ||
  bad "put back halfway: $(cat /vol/mb/notify.conf), $(get data_put)"
kept_fresh
echo other > /vol/mb/notify.conf
echo exited > /fake/c/mb/status
status data_put mowbite "$kept"
: > /fake/calls
recover
[ "$(cat /vol/mb/notify.conf)" = other ] && [ -z "$(get data_put)" ] && called "^restart mowbite" && ! called "^stop" ||
  bad "stopped before what it had was kept: $(cat /vol/mb/notify.conf)"
kept_fresh
echo exited > /fake/c/mb/status
status data_put mowbite "$kept" "$kept"
status pending_mowbite rb-1 r/mowbite:latest sha256:new
: > /fake/calls
recover
! called "^restart" || bad "started though it waits to be seen running"
kept_fresh
: > /fake/fail_put
status data_put mowbite "$kept" "$kept"
recover
[ "$(get mowbite)" = "error data_put" ] || bad "a failed putting back halfway: $(get mowbite)"
fresh
status data_put mowbite /st/data/mowbite-1
: > /fake/calls
recover
! called "^restart" && [ -z "$(get data_put)" ] || bad "stopped before it stopped the part: started again though it runs"
status data_put mowbite /st/data/mowbite-1 -
recover
[ "$(get mowbite)" = "error data_put" ] && [ -z "$(get data_put)" ] || bad "its copy gone, but put back: $(get mowbite)"

# --- stopped while it restarted a container: docker leaves that one off ---
# (with the updater's own hold and restart. the broker in OpenMower's container as in its legacy image, or on its own)
HOLD_WAIT=0
legacy() {
  eval "$(sed -n '/^hold() {/,/^}/p; /^rehold() {/,/^}/p; /^unhold() {/,/^}/p; /^can_hold() {/,/^}/p' /r/updater.sh)"
  eval "$(grep '^restart() {' /r/updater.sh)"
  mower() { running om && cat /fake/mower; }
  om_brokers() { own_broker; running om || return 2; }
  hold_pub() { running om && echo "held" >> /fake/calls; }
  on_broker() { running om; }
  seen() { echo "seen $1 $2" >> /fake/calls; running om && [ "$(image_of om)" = "$2" ]; }
  compose() {
    echo "compose $*" >> /fake/calls
    # (as it does: the one before goes, an up that finds the new one starts it)
    box_at om "$(id_of "$(cat /fake/omref)")" "$(cat /fake/omref)"
  }
}
# OpenMower's update cut short: the new container made and the one before stopped (both), that one gone (named), the new
# one under its name but not started (made). with its note, or as a version before it left it (old)
cut_fresh() {
  fresh
  rm -rf /fake/c/0123456789ab_om
  printf 'r/om:edge sha256:new r/om@sha256:dnew\nr/om:rb-1 sha256:om r/om@sha256:dom\n' > /fake/refs
  printf 'sha256:om l1\nsha256:new l2\n' > /fake/layers
  echo r/om:edge > /fake/omref
  status pending_openmower r/om:rb-1 r/om:edge sha256:new sha256:new
  echo exited > /fake/c/om/status
  case $1 in
  both) box_at 0123456789ab_om sha256:new r/om:edge && echo created > /fake/c/0123456789ab_om/status ;;
  named) rm -r /fake/c/om && box_at 0123456789ab_om sha256:new r/om:edge && echo created > /fake/c/0123456789ab_om/status ;;
  made) box_at om sha256:new r/om:edge && echo created > /fake/c/om/status ;;
  esac
  case $2 in old) status result interrupted ;; *) status result running && status stopping om ;; esac
  : > /fake/calls
}
for how in both named made; do
  for note in noted old; do
    cut_fresh $how $note
    (legacy && left_names && recover)
    [ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(cat /fake/c/om/image)" = sha256:new ] && [ "$(cat /fake/c/om/status)" = running ] &&
      [ "$(grep -c '^compose .* up -d' /fake/calls)" = 1 ] && [ ! -e /fake/c/0123456789ab_om ] && ! grep -q '^stopping\|^pending_' /st/status ||
      bad "OpenMower's update cut short ($how, $note): $(get openmower), $(cat /fake/c/om/status 2>&1), $(echo /fake/c/*), $(grep '^stopping\|^pending_' /st/status)"
    # (the schedule held once its broker is back, before it's looked at)
    [ "$(first '^held')" -lt "$(first '^seen')" ] || bad "cut short ($how, $note): not held: $(tr '\n' '|' < /fake/calls)"
  done
done
# (the new one ends at once and its broker with it: the one before again)
cut_fresh made noted
(
  legacy
  seen() { [ "$(image_of om)" = "$2" ] && [ "$2" != sha256:new ] && return 0; echo exited > /fake/c/om/status; return 1; }
  left_names && recover
)
[ "$(get openmower)" = rolled_back ] && [ "$(cat /fake/c/om/image)" = sha256:om ] && [ "$(cat /fake/c/om/status)" = running ] && ! grep -q '^stopping\|^pending_' /st/status ||
  bad "cut short, the new one doesn't run: $(get openmower), $(cat /fake/c/om/image /fake/c/om/status | tr '\n' ' ')"
# (asked for or at night too, not only at its start. not while it runs and the mower is out)
cut_fresh made old
(legacy && find_parts() { :; } && tidy() { :; } && check_all() { :; } && run night mowbite)
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(cat /fake/c/om/status)" = running ] || bad "cut short, a run later: $(get openmower), $(cat /fake/c/om/status)"
cut_fresh made old
box_at om sha256:new r/om:edge
echo "0 MOWING" > /fake/mower
(legacy && find_parts() { :; } && tidy() { :; } && check_all() { :; } && run night mowbite)
[ -n "$(get pending_openmower)" ] && ! called '^compose' && ! called '^held' || bad "seen to while it mows: $(tr '\n' '|' < /fake/calls)"
# (next to MowBite OS never)
cut_fresh made noted
(legacy && os_host() { return 0; } && left_names && recover)
[ "$(cat /fake/c/om/status)" = created ] && ! called '^compose\|^start' || bad "cut short: started next to MowBite OS"
# a restart without an update cut short (its page's button, a calibration, sound settings, back to the version before, a
# part's data): started again as it is, the ones stopped by hand stay so
cut_short() { (legacy && docker() { case $1 in restart) echo exited > "/fake/c/$2/status" && exit 9 ;; *) command docker "$@" ;; esac; } && compose() { echo exited > /fake/c/om/status && exit 9; } && "$@"); }
for w in "restart_box om" "restart_box mb" "change calib back" "change sound back" back_openmower back_image; do
  fresh
  box_at off sha256:x r/x:1
  echo exited > /fake/c/off/status
  printf 'om\nmb\n' > /st/containers
  status openmower_prev r/om@sha256:p
  c=om
  case $w in *mb) c=mb ;; esac
  (
    calib_run() { echo "back x"; }
    keep_back() { echo rb-1; }
    in_registry() { return 0; }
    om_fw_differs() { return 1; }
    layers() { :; }
    need_mb() { echo 1; }
    free_mb() { echo 9999; }
    with_progress() { :; }
    newest_back() { echo rb-1; }
    leave_out() { :; }
    # shellcheck disable=SC2086
    case $w in back_image) box() { echo om; } && cut_short back_image mowbite ;; *) cut_short $w ;; esac
  )
  [ "$(cat /fake/c/$c/status)" = exited ] && [ "$(get stopping)" = $c ] || bad "$w: not noted when it was cut short: $(cat /fake/c/$c/status), $(get stopping)"
  : > /fake/calls
  (legacy && left_names && recover)
  [ "$(cat /fake/c/$c/status)" = running ] && [ -z "$(get stopping)" ] && [ "$(cat /fake/c/off/status)" = exited ] || bad "$w cut short: $c $(cat /fake/c/$c/status), noted $(get stopping)"
done
# (done as it should: nothing noted any more. on the way to MowBite OS it's left to that)
fresh
printf 'om\nmb\n' > /st/containers
(legacy && look_boxes() { :; } && restart_box mb && restart_box om)
[ "$(get restarted | cut -d' ' -f1,2)" = "om done" ] && [ -z "$(get stopping)" ] || bad "restarted: $(get restarted), noted $(get stopping)"
status stopping om
status switch_os os
echo exited > /fake/c/om/status
(legacy && left_names && recover)
[ "$(cat /fake/c/om/status)" = exited ] && [ -z "$(get stopping)" ] || bad "on the way to MowBite OS: started all the same"
rm -rf /fake/c/off /fake/omref /st/containers

# --- what a restart of OpenMower by hand would end, looked at when asked ---
for w in "0 false 0|none" "2 true 0|paused" "2 false 2|paused" "2 false 0|none" "x|params"; do
  fresh
  # shellcheck disable=SC2086
  if [ "${w%|*}" = x ]; then rm /fake/om_logic; else om_set ${w%|*}; fi
  held_look
  [ "$(get openmower_held | cut -d' ' -f1)" = "${w#*|}" ] || bad "held (${w%|*}): $(get openmower_held)"
done
[ "$(get openmower_held)" = "params $(cat /fake/now)" ] || bad "held: without when: $(get openmower_held)"
# (not on automatic now: what it starts with, from its file or in its legacy mode from its environment. neither can be
# read: no telling)
for w in "mower_logic:\n  automatic_mode: 2\n||automatic" "mower_logic:\n  automatic_mode: 1\n||none" "ll: {}\n||none" "\tx: 1\n||params" "-||params" \
  "mower_logic:\n  automatic_mode: 1\n|OM_LEGACY_CONFIG_MODE=True\nOM_AUTOMATIC_MODE=2\n|automatic" \
  "mower_logic:\n  automatic_mode: 2\n|OM_LEGACY_CONFIG_MODE=True\nOM_AUTOMATIC_MODE=1\n|none" "-|OM_LEGACY_CONFIG_MODE=True\n|none" "ll: {}\n|-|params"; do
  fresh
  f=${w%%|*} e=${w#*|} e=${e%|*}
  # shellcheck disable=SC2059
  if [ "$f" = - ]; then rm /vol/params/mower_params.yaml; else printf "$f" > /vol/params/mower_params.yaml; fi
  # shellcheck disable=SC2059
  case $e in '') ;; -) : > /fake/environ ;; *) printf "$e" > /fake/environ ;; esac
  held_look
  [ "$(get openmower_held | cut -d' ' -f1)" = "${w##*|}" ] || bad "held, not on automatic ($w): $(get openmower_held)"
  rm -f /fake/environ
done
fresh
rm /fake/om_logic
echo exited > /fake/c/om/status
held_look
[ "$(get openmower_held | cut -d' ' -f1)" = none ] || bad "held: OpenMower stopped: $(get openmower_held)"
# (back to the version before, asked for after that: not when it's paused meanwhile. without having asked, or told so, it goes on)
for w in "none|0|error paused asked" "none|1900|back" "paused|0|back" "|0|back"; do
  fresh
  status openmower_prev r/om@sha256:p
  om_set 2 true 0
  [ -z "${w%%|*}" ] || status openmower_held "${w%%|*}" $(($(cat /fake/now) - $(echo "$w" | cut -d'|' -f2)))
  om_back
  case $(get openmower) in "${w##*|}"*) ;; *) bad "back, held (${w%|*}): $(get openmower)" ;; esac
done

# --- the mower leaves the dock while the last looks before a restart are taken ---
fresh
(om_held() { echo "0 MOWING" > /fake/mower; } && change calib "ll/services/diff_drive/ticks_per_m 1200" later)
[ "$(get calib | cut -d' ' -f1)" = waiting ] && ! called '^restart\|^run' || bad "a calibration as the mower leaves: $(get calib), $(tr '\n' '|' < /fake/calls)"
# (an app's update: while its data is copied)
img_update() {
  MANUAL=1
  ref_of() { echo r/mowbite:beta; }
  image_target() { echo r/mowbite:beta; }
  remote_digest() { echo sha256:dnew; }
  known_as() { echo r/mowbite@sha256:dold; }
  digests_in() { echo sha256:dnew; }
  layers() { :; }
  need_mb() { echo 1; }
  free_mb() { echo 99999; }
  keep_back() { echo r/mowbite:rb; }
  undo_back() { echo "undo $*" >> /fake/calls; }
  id_of() { echo sha256:new; }
  with_progress() { :; }
  update_image mowbite
  echo $? > /fake/said
}
fresh
(keep_data() { echo "0 MOWING" > /fake/mower; }; img_update)
[ "$(cat /fake/said)" = 2 ] && ! called '^restart' && [ -z "$(get mowbite_running)" ] && called '^undo r/mowbite:rb r/mowbite:beta' && [ -z "$(get pending_mowbite)" ] || bad "an update as the mower leaves: $(cat /fake/said), $(tr '\n' '|' < /fake/calls)"
# (and through: the version that runs is said with it)
fresh
(keep_data() { :; }; img_update)
[ "$(cat /fake/said)" = 0 ] && [ "$(get mowbite | cut -d' ' -f1)" = updated ] && [ -n "$(get mowbite_running)" ] || bad "an update of an app: $(cat /fake/said), $(get mowbite), runs $(get mowbite_running)"
rm -f /fake/said

# --- what a pull by its digest leaves ---
fresh
printf '<none> sha256:d1 sha256:i1\n<none> sha256:d2 sha256:i2\nedge sha256:d3 sha256:i3\n<none> <none> sha256:i4\n' > /fake/rows/r_om
echo sha256:i2 > /fake/c/mb/image
tidy
called "rmi r/om@sha256:d1" && [ "$(grep -c '^rmi' /fake/calls)" = 1 ] || bad "what a pull by its digest left: $(grep '^rmi' /fake/calls | tr '\n' ' ')"
: > /fake/calls
status pending_openmower rb-1 r/om:edge sha256:new
tidy
! called "^rmi" || bad "tidied while OpenMower waits to be seen running"

# --- the rest of a request after its own update ---
fresh
status after_self all
rest_after_self
[ "$(tr '\n' ' ' < "$REQ")" = "now openmower all now mowbite all " ] && [ -z "$(get after_self)" ] || bad "all of it again: $(cat "$REQ")"
rm -f "$REQ"
status after_self mowbite openmower
rest_after_self
[ "$(tr '\n' ' ' < "$REQ")" = "now mowbite now openmower " ] || bad "the parts again: $(cat "$REQ")"
rm -f "$REQ"
rest_after_self
[ ! -e "$REQ" ] || bad "asked though nothing waited"

fi

if on self; then
# --- its own update ---
# (self.sh as the helper runs it, its time going on by its sleeps. the new version starts at once (starts) or at a
# second (at=), its page answers (page) until a second (until=))
selfrun() {
  echo 0 > /fake/clock
  rm -f /fake/starts /fake/page /fake/page_until /fake/crashloop /fake/compose_fail /fake/compose_drop /fake/norestart /fake/start_at /st/status /st/log
  box_at me sha256:old r/updater:latest
  printf 'r/updater:latest sha256:new r/updater@sha256:dnew\nr/updater:previous sha256:old r/updater@sha256:dold\n' > /fake/refs
  for o in "$@"; do
    case $o in
    at=*) echo "${o#at=}" > /fake/start_at ;;
    until=*) echo "${o#until=}" > /fake/page_until ;;
    no=*) sed -i "\|^${o#no=} |d" /fake/refs ;;
    *) : > "/fake/$o" ;;
    esac
  done
  : > /fake/calls
  PATH=/fake/self:$PATH sh /self.sh r/updater:latest r/updater:previous > /dev/null 2>&1
}
back() { called "^tag r/updater:previous r/updater:latest"; }
stays() { grep -q "runs and answers" /st/log && ! back && [ -z "$(get updater_failed)" ]; }
selfrun starts page
stays || bad "its new version runs and answers, but it went back"
selfrun page at=60
stays || bad "a minute to start, but it went back"
selfrun page
back && [ "$(get updater_failed)" = "sha256:new sha256:dnew" ] && [ "$(grep -c '^compose' /fake/calls)" = 2 ] || bad "never said it started: $(get updater_failed)"
selfrun starts
back && grep -q "didn't come up or didn't answer" /st/log || bad "its page doesn't answer, but it stays"
selfrun starts page crashloop
back || bad "starting again and again, but it stays"
selfrun starts page norestart
back || bad "not started anew, but it stays"
selfrun starts page compose_fail
back && [ -z "$(get updater_failed)" ] && grep -q "couldn't be started" /st/log && [ "$(grep -c '^compose' /fake/calls)" = 2 ] ||
  bad "compose failed: left out $(get updater_failed), the one before not started again"
grep -q "the one before couldn't be started either" /st/log || bad "compose failed twice, nothing said of the way back"
# (its stack as it was before the first up: asked again there'd be none)
selfrun starts page compose_drop
back && [ -d /fake/c/me ] && [ "$(grep -c '^compose -p proj --project-directory /stk -f /stk/compose.yaml up ' /fake/calls)" = 2 ] &&
  ! grep -q "started either" /st/log || bad "no container while it's made anew: the one before not started in its stack: $(grep '^compose' /fake/calls | tr '\n' '|')"
selfrun page at=170
stays || bad "started within three minutes, then 45 s on that start, but it went back"
selfrun page at=185
back || bad "started after three minutes, but it stays"
selfrun starts page until=50
stays || bad "answered its 45 s, but it went back"
selfrun starts page until=45
back || bad "stopped answering within its 45 s, but it stays"
selfrun starts page no=r/updater:latest
! called "^compose" && ! back || bad "no new image, but started"
selfrun starts page no=r/updater:previous
! called "^compose" || bad "no way back, but started"
fi

if on nokeep planner firmware; then
# --- OpenMower without a copy ---
# (OpenMower r/om:edge with layers l1 l2 l3, its new version l1 n2 n3 of 201 MB packed: 1000 MB missing x5 and 1 GB
# don't fit in 1500 MB free, with 600 MB of build cache and the image that runs gone all of it does. the planner pl
# built on it, an older planner image r/pl:before-1 with one of its layers, an image of its own with only l1 and
# MowBite on others. compose, the downloads, the registry and github as functions)
PLANNER=pl
# (its build cache cleared too, docker here is the script)
PRUNE=1
C1=1111111111111111111111111111111111111111
mkdir -p /stk /stkpl
: > /stk/compose.yaml
NK_REFS='r/om:edge sha256:om r/om@sha256:dom
r/pl:edge sha256:pl -
r/pl:before-1 sha256:pl0 -
r/om:mine sha256:loc -
r/mowbite:latest sha256:mb r/mowbite@sha256:dmb'
nk_fresh() {
  fresh
  rm -rf /fake/sizes /fake/c/pl /fake/c/x /fake/builds /fake/pull_fail /fake/back_fail /fake/build_fail /fake/nostart* /fake/reg_gone /fake/reg_down /fake/gh_down /fake/no_ids /fake/rm_fail_* /fake/rm_cut_* /fake/page /fake/no_list /fake/external
  printf '%s\n' "$NK_REFS" > /fake/refs
  printf 'sha256:om l1 l2 l3\nsha256:pl l1 l2 l3 p1\nsha256:pl0 l1 l2 p0\nsha256:loc l1 l9\nsha256:mb m1\n' > /fake/layers
  box_at pl sha256:pl r/pl:edge
  printf '# its stack\nVERSION="edge"\n' > /stk/.env
  rm -f /stkpl/.env*
  echo 1500 > /fake/free
  echo 629145600 > /fake/cache
  check_room
  status parts openmower:om:openmower planner:pl:build mowbite:mb:image
  status planner_image sha256:pl
  status planner_built "$C1"
  status planner_base_id sha256:om
  : > /fake/calls
  WHY=request MANUAL=1 ANYWAY=1 NOKEEP=
  nk_next=
  nk_start=
  gone_next=
  rebuilt=
}
free_mb() { cat /fake/free; }
check_room() { echo "cache $(cat /fake/cache)" > "$STATE/room"; }
remote_digest() { echo sha256:dnew; }
# (a layer as its registry lists it: its short name, its size and the whole digest, that one only for gzip)
# shellcheck disable=SC2218
( docker() { case $* in *--raw*) printf '{"config":{"mediaType":"application/vnd.oci.image.config.v1+json","digest":"sha256:%064d","size":9},"layers":[{"mediaType":"application/vnd.oci.image.layer.v1.tar+gzip","digest":"sha256:%064d","size":77},{"mediaType":"application/vnd.docker.image.rootfs.diff.tar.gzip","digest":"sha256:%064d","size":78},{"mediaType":"application/vnd.oci.image.layer.v1.tar+zstd","digest":"sha256:%064d","size":79}]}' 0 1 2 3 ;; esac; }
  timeout() { shift && "$@"; }
  [ "$(layers r/om:edge)" = "$(printf '000000000000 77 sha256:%064d\n000000000000 78 sha256:%064d\n000000000000 79 -' 1 2)" ] || bad "room: the layers read as: $(layers r/om:edge)"
  exit "$fails" ) || fails=$?
layers() { printf 'aaaaaaaaaaaa 1048576\nbbbbbbbbbbbb 104857600\ncccccccccccc 104857600\n'; }
diff_ids() { [ -e /fake/no_ids ] || printf 'l1\nn2\nn3\n'; }
in_registry() { [ -e /fake/reg_down ] && return 2; ! grep -qxF "$1" /fake/reg_gone 2> /dev/null; }
want_of() { [ -e /fake/gh_down ] && return 1; echo "$C1 v1.0.0 release"; }
# (the planner's stack: OPENMOWER_VERSION in its .env, edge without it. what compose names, OpenMower's by its VERSION)
plv() { v=${OPENMOWER_VERSION:-$(sed -n 's/^OPENMOWER_VERSION="\(.*\)"$/\1/p' /stkpl/.env 2> /dev/null | tail -n1)}; echo "${v:-edge}"; }
base_of() { [ "$1" = pl ] && echo "r/om:$(plv)"; }
named_of() { if [ "$1" = pl ]; then echo "r/pl:$(plv)"; elif [ "$1" = om ]; then echo "r/om:$(om_version)"; else ref_of "$1"; fi; }
context_of() { [ "$1" = pl ] && echo https://github.com/x/pl.git#main; }
with_progress() {
  shift 2
  "$@"
}
pull_image() {
  echo "pull $1" >> /fake/calls
  [ -e /fake/pull_fail ] && return 1
  case $1 in
  *@*) [ ! -e /fake/back_fail ] && echo "$1 sha256:om $1" >> /fake/refs && echo "sha256:om l1 l2 l3" >> /fake/layers ;;
  *) sed -i "\\|^$1 |d" /fake/refs && echo "$1 sha256:new r/om@sha256:dnew" >> /fake/refs && echo "sha256:new l1 n2 n3" >> /fake/layers ;;
  esac
}
# (rm, build and up of a stack's service, an image built anew each time)
compose() {
  local c="$2" r n
  shift 2
  # (without its folder and files it has nothing to go by)
  case $(stack_of "$c") in "proj|/"*) ;; *) return 1 ;; esac
  echo "compose $c $*" >> /fake/calls
  case " $* " in
  *" rm "*)
    # (stopped first. rm_cut_<name>: the power gone right then)
    echo exited > "/fake/c/$c/status"
    [ ! -e "/fake/rm_cut_$c" ] || { rm "/fake/rm_cut_$c" && exit 9; }
    [ ! -e "/fake/rm_fail_$c" ] && rm -rf "/fake/c/$c"
    ;;
  *" pull "*) pull_image "$(named_of "$c")" ;;
  *" build "*)
    # (with an id in it only on that version of OpenMower)
    [ -e /fake/build_fail ] && { [ ! -s /fake/build_fail ] || [ "$(id_of r/om:edge)" = "$(cat /fake/build_fail)" ]; } && return 1
    n=$(($(cat /fake/builds 2> /dev/null || echo 0) + 1)) && echo $n > /fake/builds
    r=$(named_of "$c")
    sed -i "\\|^$r |d" /fake/refs
    echo "$r sha256:b$n -" >> /fake/refs
    echo "sha256:b$n l1 n2 n3 p1" >> /fake/layers
    ;;
  *" up "*)
    [ ! -e "/fake/up_fail_$c" ] || return 1
    r=$(named_of "$c")
    mkdir -p "/fake/c/$c"
    echo "$r" > "/fake/c/$c/ref"
    id_of "$r" > "/fake/c/$c/image"
    case " $* " in *" --no-start "*) echo created ;; *) echo running ;; esac > "/fake/c/$c/status"
    echo s0 > "/fake/c/$c/started"
    if [ "$c" = om ]; then printf 'bind|/vol/params|/data/params|true\nbind|/vol/ros|/data/ros|true\n'; fi > "/fake/c/$c/mounts"
    ;;
  esac
}
restart() {
  echo "restart $1 $2" >> /fake/calls
  compose 1 "$(box "$1")" up -d "$(service "$(box "$1")")" && seen "$1" "$2"
}
# (a new version that doesn't run: its id in nostart, or nostart_<part>. external: as with OM_PLANNER=external, OpenMower
# answers only while the planner runs, the planner only while OpenMower runs)
seen() {
  fw_failed=
  echo "seen $1 $2" >> /fake/calls
  [ "$(image_of "$(box "$1")")" = "$2" ] && ! grep -qx "$2" /fake/nostart 2> /dev/null && [ ! -e "/fake/nostart_$1" ] || return 1
  [ ! -e /fake/external ] || if [ "$1" = openmower ]; then running pl; else running om; fi
}
mower() { if [ -e /fake/external ] && [ -d /fake/c/om ] && ! running pl; then echo "0 unknown"; else cat /fake/mower; fi; }
id() { cat "/fake/c/$1/image" 2> /dev/null; }
nokeep() { NOKEEP=1 WHY=nokeep update_openmower; }

# (restarts and the .env put back as the updater does them, the planner started by OpenMower's start)
real() {
  eval "$(grep '^restart() {' /r/updater.sh)"
  eval "$(sed -n '/^undo_change() {/,/^}/p' /r/updater.sh)"
  om_external() { [ -e /fake/external ]; }
}
pf_fresh() {
  nk_fresh
  : > /fake/external
  echo 99999 > /fake/free
}
# on after the power was gone, as at its start
nk_on() {
  held=
  left_names
  find_parts
  recover
  WHY=start MANUAL='' ANYWAY='' update_openmower
}
pl_tags() { grep '^r/pl:' /fake/refs | cut -d' ' -f1 | sort -u | tr '\n' ' '; }

if on nokeep; then
# offered
nk_fresh
update_openmower
[ "$(get openmower | cut -d' ' -f1)" = nospace ] && [ "$(get openmower_nokeep)" = "yes 201 planner r/om:edge,r/pl:edge r/pl:before-1" ] ||
  bad "nokeep: not offered: $(get openmower), $(get openmower_nokeep)"
! called "^compose" && ! called "^rmi" && [ "$(id om)" = sha256:om ] || bad "nokeep: only offered, but something changed"
# (a version with a layer that's in no image that runs: what's here of any image isn't downloaded again)
nk_fresh
echo 'sha256:old l1 n2 x3' >> /fake/layers
[ "$(need_mb r/om:edge)" = 500 ] || bad "room: a layer of another image here, but: $(need_mb r/om:edge) MB"
echo 'sha256:had l1 n2 n3' >> /fake/layers
[ "$(need_mb r/om:edge)" = 0 ] || bad "room: all of it here, but: $(need_mb r/om:edge) MB"
nk_fresh
echo 'sha256:old l2 n2 n3' >> /fake/layers
[ "$(need_mb r/om:edge)" = 1000 ] || bad "room: the same layers on another one below, but: $(need_mb r/om:edge) MB"
( layers_full() { read -r _ size _ && echo "$size"; }
  nk_fresh
  [ -z "$(need_mb r/om:edge)" ] || bad "room: a layer's size missing, but: $(need_mb r/om:edge) MB"
  exit "$fails" ) || fails=$?
# (what a layer takes unpacked from the end of its file at ghcr: 100 MB packed and 200 MB unpacked, 10 % more. x5 for one
# without an answer, not packed by gzip, with less than it has packed or too big for the 4 bytes)
(
  wget() {
    o='' u='' auth=''
    while [ $# -gt 0 ]; do case $1 in -O) o=$2 && shift ;; --header) auth=$2 && shift ;; http*) u=$1 ;; esac; shift; done
    case $u in
    "https://ghcr.io/token?scope=repository:a/om:pull") [ ! -e /fake/no_token ] && echo '{"token":"t1"}' ;;
    https://ghcr.io/v2/a/om/blobs/sha256:full) [ "$auth" = "Authorization: Bearer t1" ] && printf '\000\000\200\014' >> "$o" ;;
    https://ghcr.io/v2/a/om/blobs/sha256:less) printf '\001\000\000\000' >> "$o" ;;
    https://ghcr.io/v2/a/om/blobs/sha256:big) printf '\000\000\200\077' >> "$o" ;;
    *) return 1 ;;
    esac
  }
  full() { echo "x $1 $2" | layers_full "${3:-ghcr.io/a/om}"; }
  got="$(full 104857600 sha256:full) $(full 104857600 sha256:gone) $(full 104857600 -) $(full 104857600 sha256:less) $(full 900000000 sha256:big) $(full 104857600 sha256:full r/om)"
  [ "$got" = "335544320 524288000 524288000 524288000 4500000000 524288000" ] || bad "room: a layer's size: $got"
  : > /fake/no_token
  [ "$(full 104857600 sha256:full)" = 524288000 ] || bad "room: no token, but: $(full 104857600 sha256:full)"
  rm /fake/no_token
  exit "$fails"
) || fails=$?
# (the schedule that can't be held: nothing downloaded, nothing offered)
nk_fresh
: > /fake/hold_fail
update_openmower
[ "$(get openmower)" = "error hold" ] && [ -z "$(get openmower_nokeep)" ] && ! called "^compose" || bad "nokeep: the schedule not held, but: $(get openmower)"
rm /fake/hold_fail
# (on automatic and paused or waiting after rain: not by itself, its restart would end that and it would set off. nor
# with its params not there, but when asked)
for w in "2 true 0:paused" "2 false 2:paused" "-:params" "2 - 0:params" "2 True 0:params"; do
  nk_fresh
  # shellcheck disable=SC2086
  if [ "${w%:*}" = - ]; then rm /fake/om_logic; else om_set ${w%:*}; fi
  WHY=night MANUAL='' ANYWAY='' update_openmower
  rc=$?
  # (not again that night: done with it)
  [ "$(get openmower)" = "error ${w#*:}" ] && [ $rc -eq 1 ] && ! called "^compose" && [ "$(id om)" = sha256:om ] ||
    bad "on automatic (${w%:*}): $(get openmower), $rc"
done
# (asked for after hearing that nothing is ended: paused since then it isn't done either, right before the restart. told
# that it is, or not asked at all, it goes on)
for w in "none|0|error paused asked" "none|1900|updated" "paused|0|updated" "params|0|updated" "|0|updated"; do
  nk_fresh
  echo 99999 > /fake/free
  [ -z "${w%%|*}" ] || status openmower_held "${w%%|*}" $(($(cat /fake/now) - $(echo "$w" | cut -d'|' -f2)))
  om_set 2 true 0
  (find_parts() { :; } && tidy() { :; } && check_all() { :; } && run request openmower)
  case $(get openmower) in "${w##*|}"*) ;; *) bad "asked for, held (${w%|*}): $(get openmower)" ;; esac
  case $w in none\|0*) [ "$(id om)" = sha256:om ] && ! called '^restart openmower' && ! grep -q ':rb-\|^pending_' /fake/refs /st/status || bad "asked for, paused since: not as it was: $(id om)" ;; esac
done
# (all asked for: its new version may only be found then, nothing was asked. as by itself, unless it was told)
for w in "|0|error paused" "none|1900|error paused" "none|0|error paused asked" "paused|0|updated"; do
  for a in all "mowbite all" "openmower all mowbite all"; do
    nk_fresh
    echo 99999 > /fake/free
    [ -z "${w%%|*}" ] || status openmower_held "${w%%|*}" $(($(cat /fake/now) - $(echo "$w" | cut -d'|' -f2)))
    om_set 2 true 0
    # shellcheck disable=SC2086
    (find_parts() { :; } && part_ids() { echo openmower; } && tidy() { :; } && check_all() { :; } && run request $a)
    case $w:$(get openmower) in *"|updated:updated "* | *"|$(get openmower):"*) ;; *) bad "$a asked for, held (${w%|*}): $(get openmower)" ;; esac
  done
done
nk_fresh
status openmower_held none "$(cat /fake/now)"
om_set 2 true 0
(find_parts() { :; } && tidy() { :; } && check_all() { :; } && run nokeep openmower)
[ "$(get openmower)" = "error paused asked" ] && [ "$(id om)" = sha256:om ] && ! grep -q '^nokeep_o\|^gone_' /st/status || bad "nokeep: asked for, paused since: $(get openmower), $(id om), $(grep '^nokeep_o\|^gone_' /st/status)"
for w in "2 false 1" "1 true 2" "0 true 2"; do
  nk_fresh
  # shellcheck disable=SC2086
  om_set $w
  WHY=night MANUAL='' ANYWAY='' update_openmower
  [ "$(get openmower | cut -d' ' -f1)" = nospace ] || bad "not paused on automatic ($w), but: $(get openmower)"
done
nk_fresh
om_set 2 true 0
WHY=request MANUAL=1 update_openmower
[ "$(get openmower | cut -d' ' -f1)" = nospace ] || bad "on automatic and paused, asked for: $(get openmower)"
# (paused during the download: asked again last before the restart, not when asked for. on automatic without a pause on)
nk_fresh
echo 99999 > /fake/free
(
  keep_data() { om_set 2 true 0; }
  WHY=night MANUAL='' ANYWAY='' update_openmower
  rc=$?
  [ "$(get openmower)" = "error paused" ] && [ $rc -eq 1 ] && called "^compose" && [ "$(id om)" = sha256:om ] && running om &&
    called "^unhold" || bad "paused during the download: $(get openmower), $(id om), $rc"
  nk_fresh
  echo 99999 > /fake/free
  WHY=request MANUAL=1 update_openmower
  [ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] || bad "paused during the download, asked for: $(get openmower)"
  exit "$fails"
) || fails=$?
nk_fresh
echo 99999 > /fake/free
# (another mode while it runs, automatic in its file: it would be on that after the restart. not when the file says
# another one too, or on automatic already)
(
  calib_run() { [ "$*" = "read mower_logic/automatic_mode" ] && printf 'mower_logic/automatic_mode %s\nbackup x\n' "$file"; }
  for w in "0 2:automatic" "1 2:automatic" "0 1:" "0 12:" "2 2:"; do
    nk_fresh
    file=${w%:*} file=${file#* }
    om_set "${w%% *}" false 0
    WHY=night MANUAL='' ANYWAY='' update_openmower
    if [ -n "${w#*:}" ]; then [ "$(get openmower)" = "error automatic" ] && ! called "^compose"; else [ "$(get openmower | cut -d' ' -f1)" = nospace ]; fi ||
      bad "it runs on ${w%:*} in its file: $(get openmower)"
  done
  exit "$fails"
) || fails=$?
# (its file can't be read: not by itself, asked for it is)
for w in "night||error params" "request|1|updated"; do
  nk_fresh
  echo 99999 > /fake/free
  rm /vol/params/mower_params.yaml
  a=${w#*|} a=${a%|*}
  (keep_data() { :; } && WHY=${w%%|*} MANUAL=$a ANYWAY=$a update_openmower)
  case $(get openmower) in "${w##*|}"*) ;; *) bad "what it starts with can't be read (${w%%|*}): $(get openmower)" ;; esac
done
nk_fresh
echo 99999 > /fake/free
om_set 2 false 1
WHY=night MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] || bad "on automatic without a pause: $(get openmower)"
# and not: each reason
nk_fresh
echo r/om@sha256:dom > /fake/reg_gone
update_openmower
[ "$(get openmower_nokeep)" = "no prev" ] || bad "nokeep: the version that runs not in its registry, but: $(get openmower_nokeep)"
nk_fresh
sed -i '/^r\/om:edge /s/ r\/om@sha256:dom$/ -/' /fake/refs
update_openmower
[ "$(get openmower_nokeep)" = "no prev" ] || bad "nokeep: one built here, but: $(get openmower_nokeep)"
nk_fresh
echo 'openmower latest' > "$CONF"
(
  # (its stack names one base whatever its .env says)
  base_of() { [ "$1" = pl ] && echo r/om:edge; }
  update_openmower
  [ "$(get openmower_nokeep)" = "no base planner" ] || bad "nokeep: another channel, the planner can't be set to it, but: $(get openmower_nokeep)"
  exit "$fails"
) || fails=$?
for w in link folder env_file; do
  nk_fresh
  case $w in link) ln -s /stk/.env /stkpl/.env ;; folder) mkdir /stkpl/.env ;; esac
  (
    [ "$w" != env_file ] || label() { case $2 in project.environment_file) echo /stkpl/other.env ;; project.working_dir) echo /stkpl ;; *) command docker inspect -f "$2" "$1" ;; esac; }
    can_follow planner r/om:latest
  ) && bad "nokeep: another channel, the planner's .env a $w, but it can be set"
  rm -rf /stkpl/.env
done
nk_fresh
echo 'openmower latest' > "$CONF"
update_openmower
[ "$(get openmower_nokeep | cut -d' ' -f1,3-)" = "yes planner - r/om:edge,r/pl:before-1,r/pl:edge" ] && [ ! -e /stkpl/.env ] && ! grep -q '^changed_' /st/status ||
  bad "nokeep: another channel with the planner on it, but: $(get openmower_nokeep), $(cat /stkpl/.env 2> /dev/null)"
(
  # (its image named the same on any)
  named_of() { echo r/pl:edge; }
  update_openmower
  [ "$(get openmower_nokeep | cut -d' ' -f1,3-)" = "yes planner r/pl:edge r/om:edge,r/pl:before-1" ] || bad "nokeep: another channel, the planner's tag comes back, but: $(get openmower_nokeep)"
  exit "$fails"
) || fails=$?
nk_fresh
printf 'VERSION="mine"\n' > /stk/.env
echo 'openmower edge' > "$CONF"
update_openmower
[ "$(get openmower_nokeep)" = "no env" ] || bad "nokeep: its .env saved with another version, but: $(get openmower_nokeep)"
rm -f "$CONF"
nk_fresh
: > /fake/no_ids
update_openmower
[ "$(get openmower_nokeep)" = "no registry" ] || bad "nokeep: the new version's layers unknown, but: $(get openmower_nokeep)"
nk_fresh
(
  layers_full() { sed 1d | cut -d' ' -f2; }
  update_openmower
  [ "$(get openmower_nokeep)" = "no registry" ] || bad "nokeep: a layer without a size taken for none: $(get openmower_nokeep)"
  exit "$fails"
) || fails=$?
nk_fresh
echo 0 > /fake/cache
check_room
update_openmower
[ "$(get openmower_nokeep)" = "no room 2029 1500" ] || bad "nokeep: no room either way, but: $(get openmower_nokeep)"
# (the image that runs counted as docker lists it, not as inspect's packed Size of containerd's store)
echo 'sha256:om 600MB' > /fake/sizes
update_openmower
[ "$(get openmower_nokeep | cut -d' ' -f1)" = yes ] || bad "nokeep: room with the image that runs gone, but: $(get openmower_nokeep)"
nk_fresh
box_at x sha256:pl0 r/pl:before-1
update_openmower
[ "$(get openmower_nokeep)" = "no box x" ] || bad "nokeep: another container on its layers, but: $(get openmower_nokeep)"
nk_fresh
: > /fake/gh_down
status planner_release v0.9.0
update_openmower
[ "$(get openmower_nokeep | cut -d' ' -f1)" = yes ] || bad "nokeep: github away, the commit it runs known, but: $(get openmower_nokeep)"
status planner_built
update_openmower
[ "$(get openmower_nokeep)" = "no github planner" ] || bad "nokeep: github away and the commit it runs unknown, but: $(get openmower_nokeep)"
# a planner on a newer beta set to stable: not built back to the older release
nk_fresh
status planner_release v1.1.0-beta.2
: > /fake/calls
update_build planner
[ "$(get planner)" = "stable_older 1.0.0" ] && ! called 'compose pl .* build' || bad "build: stable built back under a newer beta: $(get planner)"
# (and not offered on its card)
status planner_built 2222222222222222222222222222222222222222
check_build planner
[ "$(get planner_available)" = "no v1.0.0" ] || bad "build: stable older offered: $(get planner_available)"
status planner_built "$C1"
status planner_release v0.9.0
update_build planner
[ "$(get planner | cut -d' ' -f1)" != stable_older ] || bad "build: an older release kept from a newer stable: $(get planner)"
# OpenMower on a release with edge picked: an edge made before it isn't a new version, left out before or not. a newer one is
(
  made_here() { echo 2026-12-14T21:51:31; }
  made_there() { cat /fake/there; }
  om_other_fw() { return 1; }
  on_release() {
    nk_fresh
    echo r/om:1.6.0 > /fake/c/om/ref
    echo "r/om:1.6.0 sha256:om r/om@sha256:dom" >> /fake/refs
    printf 'VERSION="1.6.0"\n' > /stk/.env
    echo 'openmower edge' > "$CONF"
    : > /fake/calls
  }
  echo 2026-12-14T20:48:43 > /fake/there
  for left in '' "sha256:dnew sha256:dnew"; do
    on_release
    status openmower_failed ${left:+"$left"}
    WHY=night MANUAL='' ANYWAY='' update_openmower
    [ "$(get openmower)" = current ] && [ "$(get openmower_available)" = "no r/om:edge" ] && ! called '^compose' && [ "$(om_version)" = 1.6.0 ] ||
      bad "edge older than the release that runs (left out: ${left:-no}), but: $(get openmower), $(get openmower_available)"
    outcome openmower skipped_failed
    check_part openmower
    [ "$(get openmower_available)" = "no r/om:edge" ] && [ -z "$(get openmower)" ] && [ -z "$(get openmower_at)" ] ||
      bad "edge older than the release that runs (left out: ${left:-no}), its card: $(get openmower_available), $(get openmower)"
  done
  for t in 2026-12-20T08:00:00 ''; do
    echo "$t" > /fake/there
    on_release
    check_part openmower
    [ "$(get openmower_available)" = "switch r/om:edge" ] || bad "edge made '$t' not offered: $(get openmower_available)"
    status openmower_failed sha256:dnew sha256:dnew
    status openmower skipped_failed
    status openmower_at 1798167765
    check_part openmower
    [ "$(get openmower_available)" = "failed r/om:edge" ] && [ "$(get openmower)" = skipped_failed ] ||
      bad "edge made '$t' and left out, but: $(get openmower_available), $(get openmower)"
  done
  rm -f "$CONF" /fake/there
  exit "$fails"
) || fails=$((fails + $?))
# when an image was made, in UTC: one built here has the time of docker's zone. what came of its build stays
(
  image_of() { echo sha256:x; }
  check_build() { :; }
  nk_fresh
  while read -r t want; do
    docker() { echo "$t"; }
    [ "$(made_here x)" = "$want" ] || bad "made at $t: $(made_here x)"
  done << EOF
2026-12-23T14:10:46.906823692+01:00 2026-12-23T13:10:46
2026-07-01T00:08:09+08:00 2026-06-30T16:08:09
2026-12-31T21:45:00.1-05:30 2027-01-01T03:15:00
2026-12-14T21:51:31.960170858Z 2026-12-14T21:51:31
2026-12-14T21:51:31Z 2026-12-14T21:51:31
EOF
  docker() { :; }
  [ -z "$(made_here x)" ] || bad "made at no time: $(made_here x)"
  docker() { echo 2026-12-23T14:10:46.9+01:00; }
  status planner updated 1798031470 v0.2.0
  status planner_at 1798031470
  check_part planner
  [ -n "$(get planner)" ] || bad "a build's outcome gone, its image made in docker's zone"
  exit "$fails"
) || fails=$((fails + $?))
# what came of a part goes once its image was made later, by hand. not while it's still to be seen running
(
  made_here() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S; }
  image_of() { cat /fake/made; }
  check_build() { :; }
  nk_fresh
  for t in 1000 3000; do
    status planner nospace 5588 1684
    status planner_at 2000
    echo $t > /fake/made
    status pending_planner x
    check_part planner
    [ -n "$(get planner)" ] || bad "outcome gone while the planner is still to be seen running"
    status pending_planner
    check_part planner
    echo "$t $(get planner) $(get planner_at)"
  done > /fake/said
  [ "$(cat /fake/said)" = "1000 nospace 5588 1684 2000
3000  " ] || bad "outcome of an image made before or after: $(tr '\n' '|' < /fake/said)"
  rm -f /fake/made /fake/said
  exit "$fails"
) || fails=$((fails + $?))
# the schedule that can't be held: asked before it builds, not built for nothing
nk_fresh
status planner_built 2222222222222222222222222222222222222222
: > /fake/hold_fail
update_build planner
[ "$(get planner)" = "error hold" ] && ! called 'compose pl .* build' && [ "$(id pl)" = sha256:pl ] && ! grep -q '^r/pl:before-2 ' /fake/refs ||
  bad "build: the schedule can't be held, but: $(get planner), $(grep '^compose' /fake/calls | tr '\n' '|')"
rm /fake/hold_fail
# asked for, not offered any more: nothing deleted
nk_fresh
echo 0 > /fake/cache
nokeep
! called "^compose" && ! called "^rmi" && [ "$(id om)" = sha256:om ] && [ -z "$(get nokeep_openmower)" ] && [ "$(get openmower | cut -d' ' -f1)" = nospace ] ||
  bad "nokeep: asked for without room, but: $(get openmower)"
# its way back gone from its registry right before: nothing deleted
nk_fresh
(
  keep_data() { echo r/om@sha256:dom > /fake/reg_gone; }
  nokeep
)
! called "^compose" && ! called "^rmi" && [ "$(id om)" = sha256:om ] && [ "$(get openmower)" = "error registry" ] &&
  [ -z "$(get nokeep_openmower)$(get gone_openmower)$(get openmower_fw_check)" ] || bad "nokeep: no way back right before, but: $(get openmower)"
nk_fresh
echo "0 MOWING" > /fake/mower
nokeep
[ $? = 2 ] && ! called "^compose" && [ "$(id om)" = sha256:om ] || bad "nokeep: out of the dock, but something changed"

# done: the builds' containers removed first, then OpenMower's, then the images
nk_fresh
nokeep
[ "$(get openmower | cut -d' ' -f1,3)" = "updated edge" ] && [ "$(id om)" = sha256:new ] && [ "$(get openmower_prev)" = r/om@sha256:dom ] ||
  bad "nokeep: not updated: $(get openmower), runs $(id om)"
[ "$(get planner | cut -d' ' -f1,3)" = "updated v1.0.0" ] && [ "$(id pl)" = sha256:b1 ] && [ "$(get planner_base_id)" = sha256:new ] &&
  [ "$(cat /fake/c/pl/status)" = running ] || bad "nokeep: the planner not built again: $(get planner), runs $(id pl)"
! grep -q '^gone_\|^nokeep_\|^openmower_missing\|^openmower_fw_check\|^changed_' /st/status || bad "nokeep: notes left: $(grep '^gone_\|^nokeep_\|^openmower_missing' /st/status)"
! grep -q 'sha256:pl0\|sha256:pl \|sha256:om' /fake/layers && grep -q '^sha256:loc ' /fake/layers && grep -q '^sha256:mb ' /fake/layers ||
  bad "nokeep: not what holds its layers deleted: $(cut -d' ' -f1 /fake/layers | tr '\n' ' ')"
[ "$(first 'compose pl .*rm')" -lt "$(first 'compose om .*rm')" ] && [ "$(first 'compose om .*rm')" -lt "$(first '^rmi')" ] &&
  [ "$(first '^rmi')" -lt "$(first '^pull r/om:edge')" ] && [ "$(first 'builder prune')" -lt "$(first '^pull')" ] ||
  bad "nokeep: not in its order: $(grep '^compose\|^rmi\|^pull\|builder' /fake/calls | tr '\n' '|')"
! grep '^compose' /fake/calls | grep -q -- ' -v' && ! grep -q '^rmi -f' /fake/calls || bad "nokeep: volumes or forced"
[ "$(grep '^pull\|^unhold\|^hold\|^restart openmower' /fake/calls | sed '/^restart openmower/q' | tail -n 4 | tr '\n' '|')" = "pull r/om:edge|unhold|hold openmower|restart openmower sha256:new|" ] ||
  bad "nokeep: not held anew right before its start: $(grep '^pull\|^unhold\|^hold\|^restart' /fake/calls | tr '\n' '|')"
[ -n "$(data_dirs openmower update)" ] && grep -q '^VERSION="edge"$' /stk/.env || bad "nokeep: its data not kept or its .env changed"

# a container's labels, its image and its stack from its note while it's gone (docker says an empty line for it)
nk_fresh
rm -rf /fake/c/om
mkdir -p /stkx
: > /stkx/.env
status gone_openmower om r/om:edge running 'projx|/stkx|/stkx/c.yaml,/stkx/d.yaml|.env,/stkx/none.env' svcx
[ "$(om_env)" = /stkx/.env ] && [ "$(service om)" = svcx ] && [ "$(ref_of om)" = r/om:edge ] ||
  bad "nokeep: from its note: $(om_env | od -c | head -n1), $(service om), $(ref_of om)"
(
  . /lib.sh
  compose 5 om rm -s -f svcx
)
called '^compose -p projx --project-directory /stkx --env-file /stkx/.env -f /stkx/c.yaml -f /stkx/d.yaml rm -s -f svcx$' ||
  bad "nokeep: compose from its note: $(grep '^compose' /fake/calls)"
# (its restart and a failed download's words as the updater has them, not as the cases here make them)
(
  . /updater.sh
  seen() { :; }
  restart openmower sha256:om
  log "openmower: downloading r/om:new"
  with_progress openmower none sh -c 'echo "{\"error\":true,\"message\":\"manifest unknown\"}"; exit 1'
  [ "$(nokeep_never r/om:new)" = unknown ] || echo never >> /fake/calls
)
# a MowBite OS host: never held from here, also when it doesn't answer
(
  . /updater.sh
  os_host() { true; }
  om_brokers() { echo own; return 2; }
  on_broker() { echo "pub $*" >> /fake/calls; }
  hold planner && echo held >> /fake/calls
)
! called '^pub\|^held' || bad "hold on an os host: $(grep '^pub\|^held' /fake/calls | tr '\n' '|')"
called '^compose -p projx --project-directory /stkx --env-file /stkx/.env -f /stkx/c.yaml -f /stkx/d.yaml up -d --no-deps --no-build --pull never --force-recreate svcx$' &&
  ! called '^never' || bad "nokeep: its restart or download from its note: $(grep '^compose\|^never' /fake/calls | tr '\n' '|')"
# OpenMower's brokers: none to ask while it's gone for its update, as before otherwise
om_brokers > /dev/null
[ $? = 2 ] || bad "nokeep: om_brokers with OpenMower gone for its update"
status gone_openmower
echo "0 MOWING" > /fake/mower
om_brokers > /dev/null
[ $? = 1 ] || bad "nokeep: om_brokers with OpenMower gone by itself"
# the interface takes nokeep only while it's offered
sed 's|^request() {.*|request() { echo "$1" >> /fake/req; plain ok; }|' /r/www/cgi-bin/updater > /fake/cgi
cgi() { REQUEST_METHOD=POST CONTENT_TYPE=application/json QUERY_STRING=$1 sh /fake/cgi > /dev/null 2>&1; }
nk_fresh
rm -f /fake/req
status openmower_nokeep no room 2029 1500
cgi nokeep=openmower
status openmower_nokeep yes 201 planner r/om:edge -
cgi nokeep=planner
cgi nokeep=openmower
cgi nokeep_both=openmower
status openmower_nokeep yes 201 planner r/om:edge - v1.6.1 v1.5.0
cgi nokeep=openmower
cgi nokeep_both=openmower
[ "$(tr '\n' '|' < /fake/req 2> /dev/null)" = "nokeep openmower|nokeep_both openmower|" ] || bad "nokeep: the interface took $(cat /fake/req 2> /dev/null | tr '\n' '|')"
# picked: only what's offered or picked before
status candidates "x1 x2"
printf 'picked omq,x1' | CONTENT_LENGTH=13 cgi conf
[ "$(conf picked)" = x1 ] || bad "picked: not only what's offered: $(conf picked)"
status candidates "x2"
printf 'picked x1,x2,x3' | CONTENT_LENGTH=15 cgi conf
[ "$(conf picked)" = x1,x2 ] || bad "picked: one picked before or offered left out: $(conf picked)"
printf 'picked omq' | CONTENT_LENGTH=10 cgi conf
[ "$(conf picked)" = none ] || bad "picked: one not offered taken: $(conf picked)"
# not offered when what holds the version that runs isn't known
nk_fresh
: > /fake/no_list
update_openmower
[ "$(get openmower_nokeep)" = "no holders" ] || bad "nokeep: holders unknown, but: $(get openmower_nokeep)"

# a container that can't be removed: nothing deleted, the ones removed back
nk_fresh
: > /fake/rm_fail_pl
nokeep
[ "$(get openmower)" = "error remove" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && ! called '^rmi' && ! called 'compose om .*rm' &&
  ! grep -q '^gone_\|^nokeep_' /st/status || bad "nokeep: the planner's container stayed: $(get openmower), $(grep '^gone_\|^nokeep_' /st/status)"
nk_fresh
: > /fake/rm_fail_om
nokeep
[ "$(get openmower)" = "error remove" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && [ "$(cat /fake/c/pl/status)" = running ] &&
  ! called '^rmi' && ! grep -q '^gone_\|^nokeep_' /st/status || bad "nokeep: OpenMower's container stayed: $(get openmower), planner $(id pl)"

# and one removed before that can't be made again: its note stays, its card with it
nk_fresh
: > /fake/rm_fail_om
(
  start_part() { [ "$1" != planner ] && compose 1 "$(box "$1")" up -d svc; }
  nokeep
)
find_parts
[ "$(get openmower)" = "error undo" ] && [ -n "$(get gone_planner)" ] && [ -z "$(get nokeep_openmower)$(get gone_openmower)" ] && ! called '^rmi' &&
  case " $(get parts) " in *" planner:pl:build "*) true ;; *) false ;; esac || bad "nokeep: one not made again: $(get openmower), $(get parts)"

# stopped while the containers are removed: on at the start, or put back while the mower mows
nk_stopped() {
  nk_fresh
  (
    box_rm() { [ "$1" != om ] || exit 9; compose 1 "$1" rm -s -f svc; ! exists "$1"; }
    nokeep
  )
}
nk_stopped
find_parts
[ "$(get nokeep_openmower | cut -d' ' -f1)" = rm ] && [ -n "$(get gone_openmower)" ] && [ -n "$(get gone_planner)" ] && [ "$(get openmower)" = replacing ] ||
  bad "nokeep: stopped while removing: $(get nokeep_openmower), $(get openmower)"
WHY=start MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && [ "$(id pl)" = sha256:b1 ] && ! grep -q '^sha256:om ' /fake/layers ||
  bad "nokeep: not on after a stop while removing: $(get openmower), $(get planner)"
nk_stopped
echo "0 MOWING" > /fake/mower
WHY=start MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower)" = "error not_docked" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && ! called '^rmi' &&
  ! grep -q '^gone_\|^nokeep_' /st/status || bad "nokeep: not put back with the mower out: $(get openmower), planner $(id pl)"
# (gone on with by itself on automatic and paused: as when it's out)
nk_stopped
om_set 2 true 0
WHY=start MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower)" = "error paused" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && ! called '^rmi' &&
  ! grep -q '^gone_\|^nokeep_' /st/status || bad "nokeep: gone on with while paused on automatic: $(get openmower), planner $(id pl)"
# (asked for: on with it)
nk_stopped
om_set 2 true 0
WHY=request MANUAL=1 update_openmower
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] || bad "nokeep: asked for while paused, not on: $(get openmower)"
om_set 0 false 0
# the power gone between a container's stop and its removal, docker leaves it off then: removed at the next start and on
# with it. OpenMower with its broker in it or apart
nk_all() { running om && running pl && ! grep -q '^gone_\|^nokeep_o\|^removing\|^stopping\|^pending_' /st/status; }
for w in om pl "om broker"; do
  nk_fresh
  : > "/fake/rm_cut_${w% *}"
  (nokeep)
  [ "$(get removing)" = "${w% *}" ] && ! running "${w% *}" || bad "nokeep: no note before $w is removed: $(get removing)"
  [ "$w" != "om broker" ] || : > /fake/hold_fail
  nk_on
  [ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && [ "$(id pl)" = sha256:b1 ] && nk_all ||
    bad "nokeep: not on after the power went while $w is removed: $(get openmower), $(id om) $(id pl), $(grep '^gone_\|^nokeep_o\|^removing' /st/status)"
done
# (its registry not there then: back as it was. the planner OpenMower waits for removed, so it isn't known to be in the dock: too)
nk_fresh
: > /fake/rm_cut_om
(nokeep)
: > /fake/reg_down
nk_on
[ "$(get openmower)" = "error registry" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && nk_all || bad "nokeep: the power gone, no registry: $(get openmower), $(id om) $(id pl)"
nk_fresh
: > /fake/external
: > /fake/rm_cut_pl
(nokeep)
nk_on
[ "$(get openmower)" = "error not_docked" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && nk_all || bad "nokeep: the power gone, the planner waited for: $(get openmower), $(id om) $(id pl)"
# (one that can't be removed is stopped all the same: started again)
for c in om pl; do
  nk_fresh
  : > /fake/rm_fail_$c
  nokeep
  [ "$(get openmower)" = "error remove" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && nk_all || bad "nokeep: $c not removed: $(get openmower), $(cat /fake/c/om/status /fake/c/pl/status | tr '\n' ' ')"
done
# (gone while the new one starts: not removed, that has what it needs also without the internet)
nk_fresh
(
  restart() { compose 1 om up -d svc && echo created > /fake/c/om/status && status stopping om && exit 9; }
  nokeep
)
: > /fake/pull_fail
nk_on
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && nk_all || bad "nokeep: the power gone as the new one starts: $(get openmower), $(id om)"
# (gone while a build that doesn't run is removed: its note stays, it's built again)
nk_fresh
(
  seen() { [ "$1" != planner ] || { : > /fake/rm_cut_pl && return 1; }; }
  nokeep
)
[ "$(get removing)" = pl ] && ! nokeep_busy || bad "nokeep: not cut short as a build is removed: $(get removing), $(get nokeep_openmower)"
status result interrupted
left_names
find_parts
[ ! -e /fake/c/pl ] && [ -n "$(get gone_planner)" ] && [ "$(gone_due)" = "planner " ] || bad "nokeep: the power gone as a build is removed: $(cat /fake/c/pl/status 2>&1), due '$(gone_due)', $(get gone_planner)"
# a build cut short while it's restarted: started again without a broker to hold the schedule at, also in a later run while
# OpenMower waits for it
for w in noted old later; do
  nk_fresh
  : > /fake/external
  : > /fake/hold_fail
  echo exited > /fake/c/pl/status
  status pending_planner r/pl:rb-1 r/pl:edge sha256:pl sha256:pl
  status result interrupted
  [ $w != noted ] || status stopping pl
  (
    held=
    restart() { start_part "$1" && seen "$1" "$2"; }
    tidy() { :; }
    check_all() { :; }
    if [ $w = later ]; then run night mowbite; else left_names && find_parts && recover; fi
  )
  nk_all && [ "$(get planner | cut -d' ' -f1)" = updated ] || bad "a build cut short ($w): $(cat /fake/c/pl/status), $(get planner), $(grep '^pending_\|^stopping' /st/status)"
done
# or its way back gone from the registry meanwhile
nk_stopped
echo r/om@sha256:dom > /fake/reg_gone
WHY=start MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower)" = "error registry" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && ! called '^rmi' &&
  ! grep -q '^gone_\|^nokeep_' /st/status || bad "nokeep: on after a stop without its way back: $(get openmower), planner $(id pl)"
# its way back gone once OpenMower is removed and OpenMower not made again: not forgotten, tried again
nk_fresh
: > /fake/up_fail_om
(
  box_rm() { compose 1 "$1" rm -s -f svc; [ "$1" != om ] || echo r/om@sha256:dom > /fake/reg_gone; ! exists "$1"; }
  nokeep
)
rm -f /fake/up_fail_om /fake/reg_gone
[ "$(get openmower)" = "error missing" ] && [ ! -e /fake/c/om ] && [ "$(get nokeep_openmower | cut -d' ' -f1)" = rm ] && [ -n "$(get openmower_missing)" ] ||
  bad "nokeep: OpenMower not made again and forgotten: $(get openmower), $(get nokeep_openmower), missing $(get openmower_missing)"
get openmower_missing | cut -d' ' -f2 > /fake/now
nokeep_due || bad "nokeep: OpenMower not made again, its next try not due"
run again openmower
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && ! grep -q '^gone_\|^nokeep_\|^openmower_missing ' /st/status ||
  bad "nokeep: not on after OpenMower wasn't made again: $(get openmower), $(get nokeep_openmower)"
# stopped while the images are deleted: the rest of them first
nk_fresh
(
  drop_image() { [ ! -e /fake/dropped ] || exit 9; : > /fake/dropped; docker rmi "$1"; }
  nokeep
)
rm -f /fake/dropped
[ "$(get nokeep_openmower | cut -d' ' -f1)" = drop ] || bad "nokeep: stopped while deleting: $(get nokeep_openmower)"
WHY=start MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower | cut -d' ' -f1)" = updated ] && ! grep -q 'sha256:pl0\|sha256:om ' /fake/layers && [ -z "$(get nokeep_holders)" ] ||
  bad "nokeep: not on after a stop while deleting: $(get openmower), $(cut -d' ' -f1 /fake/layers | tr '\n' ' ')"

# a download that fails: OpenMower missing, tried again, then done
nk_fresh
: > /fake/pull_fail
nokeep
# shellcheck disable=SC2046
set -- $(get openmower_missing)
[ "$(get openmower)" = "error missing" ] && [ "$1" = 0 ] && [ "$2" -gt "$(cat /fake/now)" ] && [ "$3 $4 $5 $6 $7" = "new r/om:edge r/om@sha256:dom r/om:edge /stk" ] &&
  [ ! -e /fake/c/om ] || bad "nokeep: a download that failed: $(get openmower), $(get openmower_missing)"
! nokeep_due || bad "nokeep: missing, but a try due"
# (the note of one that's there again goes, also while OpenMower's download is missing)
status gone_mowbite mb x
find_parts
[ -z "$(get gone_mowbite)" ] || bad "nokeep: a note kept of one that's there: $(get nokeep_openmower)"
case " $(get parts) " in *" openmower:om:openmower "*" planner:pl:build "*) ;; *) bad "nokeep: what's missing not a part any more: $(get parts)" ;; esac
check_part openmower
check_part planner
[ "$(get openmower_available | cut -d' ' -f1)" = yes ] && [ "$(get planner_available)" = "yes v1.0.0" ] && [ "$(label pl service)" = svc ] ||
  bad "nokeep: missing, its card: $(get openmower_available), $(get planner_available)"
(back_openmower) || [ "$(get openmower)" = "error nokeep" ] || bad "nokeep: back to the version before while it's missing: $(get openmower)"
echo 2000000000 > /fake/now
nokeep_due || bad "nokeep: a try not due after its time"
n=1
while [ $n -le 6 ]; do WHY=again MANUAL='' ANYWAY='' update_openmower; n=$((n + 1)); done
[ "$(get openmower_missing | cut -d' ' -f1,2)" = "6 -" ] && ! nokeep_due || bad "nokeep: after six tries: $(get openmower_missing)"
[ "$(grep -c '^pull' /fake/calls)" = 7 ] || bad "nokeep: tries: $(grep -c '^pull' /fake/calls)"
WHY=night MANUAL='' ANYWAY='' update_openmower
[ "$(grep -c '^pull' /fake/calls)" = 7 ] || bad "nokeep: tried again at night"
nk_start=1
nokeep_due && nk_start= || bad "nokeep: no try at its start"
WHY=request update_openmower
[ "$(get openmower_missing | cut -d' ' -f1)" = 0 ] && [ "$(get openmower_missing | cut -d' ' -f2)" != - ] || bad "nokeep: a tap didn't start its tries anew: $(get openmower_missing)"
rm /fake/pull_fail
# (and the schedule can't be held while it's missing: the broker in its container)
(
  hold() { echo "hold $1" >> /fake/calls; [ -d /fake/c/om ]; }
  WHY=again MANUAL='' ANYWAY='' update_openmower
)
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && [ "$(id pl)" = sha256:b1 ] && [ -z "$(get openmower_missing)$(get nokeep_openmower)" ] ||
  bad "nokeep: a try after the download failed: $(get openmower), $(get planner)"
# downloaded on a later try, it doesn't run and the mower's out meanwhile: there, not missing any more
nk_fresh
: > /fake/pull_fail
nokeep
rm /fake/pull_fail
echo sha256:new > /fake/nostart
echo "0 MOWING" > /fake/mower
WHY=again MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower)" = unconfirmed ] && [ -e /fake/c/om ] && [ -z "$(get openmower_missing)" ] && [ "$(get nokeep_openmower | cut -d' ' -f1)" = back ] ||
  bad "nokeep: there again but not seen running: $(get openmower), $(get openmower_missing)"
# the version before started by hand meanwhile: said so, not taken for the new one
nk_fresh
: > /fake/pull_fail
nokeep
printf 'r/om@sha256:dom sha256:om r/om@sha256:dom\nr/om:edge sha256:om r/om@sha256:dom\n' >> /fake/refs
echo "sha256:om l1 l2 l3" >> /fake/layers
box_at om sha256:om r/om:edge
WHY=again MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower)" = "rolled_back hand" ] && [ -z "$(get openmower_prev)$(get nokeep_openmower)$(get openmower_missing)" ] ||
  bad "nokeep: the version before by hand: $(get openmower), prev $(get openmower_prev)"
# one its registry doesn't have: back to the one before at once
nk_fresh
(
  pull_image() {
    echo "pull $1" >> /fake/calls
    case $1 in
    *@*) echo "$1 sha256:om $1" >> /fake/refs && echo "sha256:om l1 l2 l3" >> /fake/layers ;;
    *) echo "Error response from daemon: manifest unknown" >> "$LOG" && return 1 ;;
    esac
  }
  nokeep
)
[ "$(get openmower)" = "rolled_back unknown" ] && [ "$(get openmower_running | cut -d' ' -f1)" = edge ] && [ "$(id om)" = sha256:om ] && [ "$(cat /fake/c/om/ref)" = r/om:edge ] && [ -z "$(get nokeep_openmower)" ] &&
  [ "$(get planner_base_id)" = sha256:om ] || bad "nokeep: a version its registry doesn't have: $(get openmower), runs $(id om)"

# the new version doesn't run: the one before back from its registry
nk_fresh
echo sha256:new > /fake/nostart
nokeep
[ "$(get openmower)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ "$(cat /fake/c/om/ref)" = r/om:edge ] || bad "nokeep: not back: $(get openmower), runs $(id om)"
[ "$(get openmower_failed)" = "sha256:new sha256:dnew" ] && called '^pull r/om@sha256:dom' && ! grep -q '^sha256:new ' /fake/layers ||
  bad "nokeep: left out $(get openmower_failed), the new one $(grep '^sha256:new' /fake/layers)"
[ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(get planner_base_id)" = sha256:om ] && [ -z "$(get nokeep_openmower)$(get gone_planner)" ] ||
  bad "nokeep: the planner not on the one before: $(get planner)"
# and its download fails too: missing, the one before is what comes
nk_fresh
echo sha256:new > /fake/nostart
(
  pull_image() {
    case $1 in *@*) return 1 ;; esac
    sed -i "\\|^$1 |d" /fake/refs
    echo "$1 sha256:new r/om@sha256:dnew" >> /fake/refs
    echo "sha256:new l1 n2 n3" >> /fake/layers
  }
  nokeep
)
[ "$(get openmower)" = "error missing" ] && [ "$(get openmower_missing | cut -d' ' -f3-)" = "back r/om:edge r/om@sha256:dom r/om:edge /stk" ] && [ ! -e /fake/c/om ] ||
  bad "nokeep: the one before not downloaded: $(get openmower), $(get openmower_missing)"
WHY=again MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ "$(id pl | cut -c1-8)" = sha256:b ] || bad "nokeep: the one before on its next try: $(get openmower)"

# stopped halfway, after the new version started
nk_fresh
(
  seen() { exit 9; }
  nokeep
)
status result running
recover
[ -n "$(get nokeep_openmower)" ] && grep -q '^VERSION="edge"$' /stk/.env || bad "nokeep: recover undid it: $(get nokeep_openmower)"
WHY=start MANUAL='' ANYWAY='' update_openmower
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && [ "$(get planner | cut -d' ' -f1)" = updated ] ||
  bad "nokeep: not on after a stop halfway: $(get openmower), $(get planner)"
# and the new version doesn't run, the mower out at the start: looked at again later, not in the dock's way
nk_fresh
(
  seen() { exit 9; }
  nokeep
)
echo sha256:new > /fake/nostart
echo "0 MOWING" > /fake/mower
run start openmower
[ "$(get openmower)" = unconfirmed ] && [ "$(get nokeep_openmower | cut -d' ' -f1)" = new ] && [ -z "$(get openmower_missing)" ] && [ -n "$nk_next" ] && ! nokeep_due ||
  bad "nokeep: a stop halfway with the mower out: $(get openmower), $(get nokeep_openmower), next $nk_next"
echo 1 > /fake/mower
echo "$nk_next" > /fake/now
nokeep_due || bad "nokeep: its next look not due"
run again openmower
[ "$(get openmower)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ -z "$(get nokeep_openmower)" ] && [ "$(get planner_base_id)" = sha256:om ] ||
  bad "nokeep: not back after a stop halfway: $(get openmower), runs $(id om)"

# the mower out of the dock once OpenMower runs: the planner built before it starts is seen all the same, a stopped one
# waits for the dock, then it's made
nk_fresh
(
  restart() { echo "0 IDLE" > /fake/mower; compose 1 "$(box "$1")" up -d svc && seen "$1" "$2"; }
  nokeep
)
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(cat /fake/c/pl/status)" = running ] ||
  bad "nokeep: the planner with the mower out: $(get planner)"
nk_fresh
echo exited > /fake/c/pl/status
(
  restart() { echo "0 IDLE" > /fake/mower; compose 1 "$(box "$1")" up -d svc && seen "$1" "$2"; }
  nokeep
)
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(get planner)" = "error gone_dock" ] && [ ! -e /fake/c/pl ] && [ "$(gone_due)" = "planner " ] ||
  bad "nokeep: the stopped planner waiting for the dock: $(get planner), due $(gone_due)"
echo 1 > /fake/mower
run again planner
[ "$(get planner)" = stopped ] && [ "$(cat /fake/c/pl/status)" = created ] && [ -z "$(get gone_planner)$(gone_due)" ] ||
  bad "nokeep: the stopped planner not made in the dock: $(get planner)"

# a build that fails stays missing, its button builds it
nk_fresh
: > /fake/build_fail
nokeep
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(get planner)" = "error gone" ] && [ ! -e /fake/c/pl ] && [ -n "$(get gone_planner)" ] &&
  [ -z "$(gone_due)" ] || bad "nokeep: a build that failed: $(get planner), due $(gone_due)"
rm /fake/build_fail
: > /fake/nostart_planner
update_build planner
[ "$(get planner)" = "error gone" ] && [ ! -e /fake/c/pl ] && [ -n "$(get gone_planner)" ] || bad "nokeep: a build that doesn't run isn't removed again: $(get planner)"
rm /fake/nostart_planner
update_build planner
[ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(cat /fake/c/pl/status)" = running ] && [ -z "$(get gone_planner)" ] || bad "nokeep: its button didn't build it: $(get planner)"

fi

if on planner; then
# --- OM_PLANNER=external: OpenMower and the planner wait for each other ---
# both built, started and seen, the planner built and started before OpenMower and seen after it
nk_fresh
: > /fake/external
nokeep
[ "$(get openmower | cut -d' ' -f1,3)" = "updated edge" ] && [ "$(id om)" = sha256:new ] && [ "$(get planner | cut -d' ' -f1,3)" = "updated v1.0.0" ] &&
  [ "$(id pl)" = sha256:b1 ] && [ "$(get planner_base_id)" = sha256:new ] && [ "$(mower)" = 1 ] ||
  bad "external: not updated: $(get openmower), $(get planner), runs $(id om) $(id pl)"
! grep -q '^gone_\|^nokeep_\|^openmower_missing\|^openmower_fw_check' /st/status && ! grep -q 'sha256:pl \|sha256:pl0\|sha256:om ' /fake/layers ||
  bad "external: notes or the old layers left: $(grep '^gone_\|^nokeep_' /st/status), $(cut -d' ' -f1 /fake/layers | tr '\n' ' ')"
[ "$(first 'compose pl .* build svc')" -lt "$(first 'compose pl up -d')" ] && [ "$(first 'compose pl up -d')" -lt "$(first '^restart openmower')" ] &&
  [ "$(first '^seen openmower')" -lt "$(first '^seen planner')" ] && [ "$(grep -c 'compose pl .* build svc' /fake/calls)" = 1 ] ||
  bad "external: not in its order: $(grep '^compose\|^restart\|^seen' /fake/calls | tr '\n' '|')"
# another tag: the planner's .env goes with it, also of a stopped one. there's none yet, or it has more in it
both_env() { echo "$(om_version) $(tr '\n' '|' < /stkpl/.env)"; }
no_rest() { ! grep -q '^gone_\|^nokeep_\|^openmower_missing\|^changed_\|^pending_' /st/status && [ ! -e /stkpl/.env.before-update ] && [ ! -e /stk/.env.before-update ]; }
for w in "running|" "running|MOWBITE_WORKERS=2\nOPENMOWER_VERSION=\"edge\"\n" "exited|"; do
  nk_fresh
  : > /fake/external
  [ "${w%%|*}" = running ] || rm /fake/external
  echo "${w%%|*}" > /fake/c/pl/status
  # shellcheck disable=SC2059
  [ -z "${w#*|}" ] || printf "${w#*|}" > /stkpl/.env
  echo 'openmower latest' > "$CONF"
  nokeep
  [ "$(get openmower | cut -d' ' -f1,3)" = "updated latest" ] && [ "$(get openmower_running | cut -d' ' -f1)" = latest ] && [ "$(id om)" = sha256:new ] && [ "$(id pl)" = sha256:b1 ] && [ "$(ref_of pl)" = r/pl:latest ] &&
    [ "$(get planner_base_id)" = sha256:new ] && no_rest && ! grep -q 'sha256:pl \|sha256:om ' /fake/layers || bad "another tag (${w%%|*}): $(get openmower), $(get planner), runs $(id om) $(id pl), $(cut -d' ' -f1 /st/status | tr '\n' ' ')"
  case "$(both_env)" in 'latest OPENMOWER_VERSION="latest"|' | 'latest MOWBITE_WORKERS=2|OPENMOWER_VERSION="latest"|') ;; *) bad "another tag (${w%%|*}): $(both_env)" ;; esac
  [ "$(cat /fake/c/pl/status)" = "$(echo "${w%%|*}" | sed 's/exited/created/')" ] || bad "another tag: the planner ${w%%|*} before, now $(cat /fake/c/pl/status)"
done
# (its image named like its container)
nk_fresh
: > /fake/external
echo 'openmower latest' > "$CONF"
sed -i 's|^r/pl:edge |pl:edge |' /fake/refs
echo pl:edge > /fake/c/pl/ref
(
  named_of() { if [ "$1" = pl ]; then echo "pl:$(plv)"; else echo "r/om:$(om_version)"; fi; }
  nokeep
  [ "$(get openmower | cut -d' ' -f1,3)" = "updated latest" ] && [ "$(get openmower_running | cut -d' ' -f1)" = latest ] && [ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(id pl)" = sha256:b1 ] && [ "$(ref_of pl)" = pl:latest ] && running pl && no_rest ||
    bad "another tag, the planner's image named like its container: $(get openmower), $(get planner), runs $(id om) $(id pl)"
  exit "$fails"
) || fails=$?
# (it doesn't run: both back on the one before. nothing deleted: nothing written)
nk_fresh
: > /fake/external
echo sha256:new > /fake/nostart
echo 'openmower latest' > "$CONF"
nokeep
[ "$(get openmower | cut -d' ' -f1)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ "$(ref_of om)" = r/om:edge ] && [ "$(id pl)" = sha256:b2 ] && [ "$(ref_of pl)" = r/pl:edge ] &&
  [ "$(both_env)" = 'edge OPENMOWER_VERSION="edge"|' ] && running pl && no_rest && ! grep -q '^sha256:new ' /fake/layers ||
  bad "another tag that doesn't run: $(get openmower), $(get planner), runs $(id om) $(id pl), $(both_env)"
nk_fresh
: > /fake/external
: > /fake/rm_fail_om
echo 'openmower latest' > "$CONF"
nokeep
[ "$(get openmower)" = "error remove" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && [ "$(om_version)" = edge ] && [ ! -e /stkpl/.env ] && no_rest ||
  bad "another tag, OpenMower not removed: $(get openmower), runs $(id om) $(id pl), $(both_env)"
# (the power gone once the planner's .env is written, and before it's noted as done)
for w in build_image keep_change "keep_change running"; do
  nk_fresh
  : > /fake/external
  echo 'openmower latest' > "$CONF"
  (
    if [ "$w" = build_image ]; then
      build_image() { exit 9; }
    else
      keep_change() {
        [ "$1" != planner ] || exit 9
        rm -f /stk/.env.before-update
        status changed_openmower
      }
    fi
    nokeep
  )
  case $w in *" running") status result running ;; esac
  [ "$(plv)" = latest ] && nokeep_busy || bad "another tag: not cut short in $w: $(both_env)"
  nk_on
  [ "$(get openmower | cut -d' ' -f1,3)" = "updated latest" ] && [ "$(get openmower_running | cut -d' ' -f1)" = latest ] && [ "$(id om)" = sha256:new ] && [ "$(ref_of pl)" = r/pl:latest ] && running pl && no_rest ||
    bad "another tag, the power gone in $w: $(get openmower), $(get planner), runs $(id om) $(id pl), $(both_env), $(grep '^changed_\|^gone_\|^nokeep_' /st/status)"
done
rm -f "$CONF"
# the new version doesn't run: the planner built on it goes with it, built again on the one before
nk_fresh
: > /fake/external
echo sha256:new > /fake/nostart
nokeep
[ "$(get openmower)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(id pl)" = sha256:b2 ] &&
  [ "$(get planner_base_id)" = sha256:om ] && [ -z "$(get nokeep_openmower)$(get gone_planner)" ] ||
  bad "external: not back: $(get openmower), $(get planner), runs $(id om) $(id pl)"
! grep -q '^sha256:b1 \|^sha256:new ' /fake/layers && [ "$(get openmower_failed)" = "sha256:new sha256:dnew" ] ||
  bad "external: the new version or the planner built on it left: $(cut -d' ' -f1 /fake/layers | tr '\n' ' ')"
# the planner can't be built: OpenMower not seen without it, no way back, looked at again with the planner built then
nk_fresh
: > /fake/external
: > /fake/build_fail
nokeep
[ "$(get openmower)" = unconfirmed ] && [ "$(id om)" = sha256:new ] && [ "$(get planner)" = "error gone" ] && [ ! -e /fake/c/pl ] &&
  [ "$(get nokeep_openmower | cut -d' ' -f1)" = new ] && [ -z "$(get openmower_failed)" ] && ! called '^pull r/om@' && [ -n "$nk_next" ] ||
  bad "external: a planner that can't be built: $(get openmower), $(get planner), $(get nokeep_openmower)"
[ "$(mower)" = "0 unknown" ] && still && [ "$(gate planner)" = still ] || bad "external: not still without the planner: $(mower)"
rm /fake/build_fail
echo "$nk_next" > /fake/now
nokeep_due || bad "external: its next look not due"
run again openmower
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && [ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(id pl)" = sha256:b1 ] &&
  ! grep -q '^gone_\|^nokeep_' /st/status || bad "external: not done on its next look: $(get openmower), $(get planner)"
# a planner that can't be built on the new version at all: after NOKEEP_TRIES looks back to the version before
nk_fresh
: > /fake/external
echo sha256:new > /fake/build_fail
nokeep
n=1
while [ "$(get openmower)" = unconfirmed ] && [ $n -lt 10 ]; do
  echo "$nk_next" > /fake/now
  run again openmower
  n=$((n + 1))
done
rm /fake/build_fail
[ $n = "$NOKEEP_TRIES" ] && [ "$(get openmower | cut -d' ' -f1)" = rolled_back ] && [ "$(id om)" = sha256:om ] && running pl &&
  [ "$(get openmower_failed | cut -d' ' -f1)" = sha256:new ] && ! grep -q '^gone_\|^nokeep_' /st/status ||
  bad "external: a planner never built on the new version, after $n looks: $(get openmower), runs $(id om), $(get nokeep_openmower)"
# its legacy image with the broker in it: none while OpenMower doesn't run, the schedule can't be held then. a new
# version that ends at once goes back to the one before all the same
nk_fresh
echo sha256:new > /fake/nostart
(
  mower() { running om && cat /fake/mower; }
  hold() { echo "hold $1" >> /fake/calls; running om && held=" own"; }
  seen() {
    echo "seen $1 $2" >> /fake/calls
    [ "$(image_of "$(box "$1")")" = "$2" ] && ! grep -qx "$2" /fake/nostart && return 0
    echo exited > "/fake/c/$(box "$1")/status"
    return 1
  }
  nokeep
)
[ "$(get openmower)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ "$(cat /fake/c/om/status)" = running ] && ! grep -q '^gone_\|^nokeep_' /st/status ||
  bad "nokeep: its broker gone with it, not back: $(get openmower), runs $(id om), $(get nokeep_openmower)"
# stuck as before: OpenMower runs on the version before, the planner gone and nothing answers. built then, not while the
# mower mows or is idle out of the dock
nk_fresh
: > /fake/external
gone_note planner "$C1 v1.0.0 release"
rm -rf /fake/c/pl
outcome planner error not_docked
[ "$(mower)" = "0 unknown" ] && [ "$(gone_due)" = "planner " ] && still || bad "external: stuck: $(mower), due $(gone_due)"
outcome planner error gone
[ "$(gone_due)" = "planner " ] || bad "external: one that failed not due without an answer"
rm /fake/external
for m in 1 "0 MOWING" "0 IDLE"; do
  echo "$m" > /fake/mower
  [ -z "$(gone_due)" ] || bad "external: one that failed due with OpenMower at $m"
done
outcome planner error not_docked
for m in "0 MOWING" "0 IDLE"; do
  echo "$m" > /fake/mower
  ! still || bad "external: still at $m"
  run again planner
  [ ! -e /fake/c/pl ] && ! called 'compose pl .* build svc' || bad "external: built at $m: $(get planner)"
done
: > /fake/external
run again planner
[ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(cat /fake/c/pl/status)" = running ] && [ -z "$(get gone_planner)$(gone_due)" ] && [ "$(mower)" = "0 IDLE" ] ||
  bad "external: not built while OpenMower doesn't answer: $(get planner)"

# --- OM_PLANNER=external with room for both: the planner built on the new version before OpenMower restarts ---
# the same tag: built before the restart, started right after OpenMower, seen after it
pf_fresh
(real && update_openmower)
[ "$(get openmower | cut -d' ' -f1,3)" = "updated edge" ] && [ "$(id om)" = sha256:new ] && [ "$(get planner | cut -d' ' -f1,3)" = "updated v1.0.0" ] &&
  [ "$(id pl)" = sha256:b1 ] && [ "$(get planner_base_id)" = sha256:new ] && [ "$(mower)" = 1 ] ||
  bad "first: not updated: $(get openmower), $(get planner), runs $(id om) $(id pl)"
[ "$(first 'compose pl .* build svc')" -lt "$(first 'compose om up -d')" ] && [ "$(first 'compose om up -d')" -lt "$(first 'compose pl up -d')" ] &&
  [ "$(first 'compose pl up -d')" -lt "$(first '^seen openmower')" ] && [ "$(grep -c 'compose pl .* build svc' /fake/calls)" = 1 ] ||
  bad "first: not in its order: $(grep '^compose\|^seen' /fake/calls | tr '\n' '|')"
! grep -q '^pending_\|^changed_' /st/status && [ ! -e /stkpl/.env ] || bad "first: notes left or the planner's .env made: $(grep '^pending_\|^changed_' /st/status)"
# (the schedule held until the planner is seen on it, and until it's back on its build before when it doesn't run)
[ "$(first '^unhold')" -gt "$(first '^seen planner')" ] || bad "first: the schedule let go before the planner was seen: $(grep '^hold\|^unhold\|^seen' /fake/calls | tr '\n' '|')"
pf_fresh
: > /fake/nostart_planner
(real && update_openmower)
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(grep -c '^seen planner' /fake/calls)" -ge 2 ] &&
  [ "$(first '^unhold')" -gt "$(grep -n '^seen planner' /fake/calls | sed -n 2p | cut -d: -f1)" ] ||
  bad "first: the schedule let go before the planner was back: $(get openmower), $(grep '^hold\|^unhold\|^seen' /fake/calls | tr '\n' '|')"
# another tag: OPENMOWER_VERSION in the planner's .env (made when there's none) and its image's tag go with it
pf_fresh
echo 'openmower latest' > "$CONF"
(real && update_openmower)
[ "$(get openmower | cut -d' ' -f1,3)" = "updated latest" ] && [ "$(get openmower_running | cut -d' ' -f1)" = latest ] && [ "$(cat /fake/c/om/ref)" = r/om:latest ] && [ "$(cat /fake/c/pl/ref)" = r/pl:latest ] &&
  [ "$(id pl)" = sha256:b1 ] && [ -n "$(get planner_running)" ] && [ "$(get planner_base_id)" = sha256:new ] && grep -q '^VERSION="latest"$' /stk/.env ||
  bad "first: not on the other tag: $(get openmower), $(get planner), runs $(cat /fake/c/om/ref) $(cat /fake/c/pl/ref)"
[ "$(cat /stkpl/.env)" = 'OPENMOWER_VERSION="latest"' ] && [ ! -e /stkpl/.env.before-update ] && ! grep -q '^changed_\|^pending_' /st/status &&
  [ "$(first 'compose pl .* build svc')" -lt "$(first 'compose om up -d')" ] || bad "first: the planner's .env: $(cat /stkpl/.env), $(grep '^changed_' /st/status)"
# (a line of its own changed, the rest of the file as it was)
pf_fresh
echo 'openmower latest' > "$CONF"
printf '# planner\nOPENMOWER_VERSION="edge"\nMOWBITE_WORKERS=2\n' > /stkpl/.env
(real && update_openmower)
[ "$(cat /stkpl/.env | tr '\n' '|')" = '# planner|OPENMOWER_VERSION="latest"|MOWBITE_WORKERS=2|' ] || bad "first: the planner's .env: $(cat /stkpl/.env | tr '\n' '|')"
pf_fresh
echo 'openmower latest' > "$CONF"
printf 'MOWBITE_WORKERS=2\n' > /stkpl/.env
(real && update_openmower)
[ "$(cat /stkpl/.env | tr '\n' '|')" = 'MOWBITE_WORKERS=2|OPENMOWER_VERSION="latest"|' ] && [ "$(id pl)" = sha256:b1 ] || bad "first: the planner's .env without the line: $(cat /stkpl/.env | tr '\n' '|')"
# the planner can't be built: OpenMower stays as it is, nothing restarted, its .env and the planner's as they were
pf_fresh
echo 'openmower latest' > "$CONF"
printf 'OPENMOWER_VERSION="edge"\n' > /stkpl/.env
: > /fake/build_fail
(real && update_openmower)
rm /fake/build_fail
[ "$(get openmower)" = "error planner" ] && [ "$(get planner)" = "error build" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] &&
  ! called 'compose om up' && ! called 'compose pl up' || bad "first: a planner that can't be built: $(get openmower), $(get planner), runs $(id om) $(id pl)"
grep -q '^VERSION="edge"$' /stk/.env && [ "$(cat /stkpl/.env)" = 'OPENMOWER_VERSION="edge"' ] && [ ! -e /stkpl/.env.before-update ] &&
  [ "$(pl_tags)" = "r/pl:before-1 r/pl:edge " ] && ! grep -q '^r/om:latest \|:rb-' /fake/refs && ! grep -q '^pending_\|^changed_' /st/status ||
  bad "first: not as it was: $(cat /stk/.env /stkpl/.env | tr '\n' '|'), $(pl_tags), $(grep '^pending_\|^changed_' /st/status)"
# (built, then OpenMower's data can't be kept: the build on the same tag gone again, the one before under it)
pf_fresh
(
  real
  keep_data() { return 1; }
  update_openmower
)
[ "$(get openmower)" = "error data" ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && [ "$(id_of r/pl:edge)" = sha256:pl ] &&
  ! grep -q ':rb-' /fake/refs && ! grep -q '^sha256:b1 ' /fake/layers && ! called 'compose om up' && ! grep -q '^pending_\|^changed_' /st/status ||
  bad "first: not as it was after its data: $(get openmower), $(pl_tags), $(cut -d' ' -f1 /fake/layers | tr '\n' ' ')"
# (the mower leaves the dock while the last look at its firmware is taken: nothing restarted, all as it was)
pf_fresh
(
  real
  fw_blocked() { echo "0 MOWING" > /fake/mower; return 1; }
  update_openmower
  echo $? > /fake/said
)
[ "$(cat /fake/said)" = 2 ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] && ! called 'compose om up' && called '^unhold' &&
  ! grep -q ':rb-' /fake/refs && ! grep -q '^pending_\|^changed_\|^openmower_fw_check' /st/status ||
  bad "first: restarted as the mower left the dock: $(cat /fake/said), $(id om), $(grep '^pending_\|^changed_\|^openmower_fw_check' /st/status)"
rm -f /fake/said
# the new version doesn't run: both back, the planner's .env and its build on the new version too
pf_fresh
echo 'openmower latest' > "$CONF"
printf 'OPENMOWER_VERSION="edge"\n' > /stkpl/.env
echo sha256:new > /fake/nostart
(real && update_openmower)
[ "$(get openmower | cut -d' ' -f1)" = rolled_back ] && [ "$(get planner)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] &&
  [ "$(cat /fake/c/pl/ref)" = r/pl:edge ] && [ "$(mower)" = 1 ] || bad "first: not back: $(get openmower), $(get planner), runs $(id om) $(id pl)"
grep -q '^VERSION="edge"$' /stk/.env && [ "$(cat /stkpl/.env)" = 'OPENMOWER_VERSION="edge"' ] && ! grep -q '^r/pl:latest \|^r/pl:rb-\|^sha256:b1 ' /fake/refs /fake/layers &&
  ! grep -q '^pending_\|^changed_' /st/status || bad "first: left after going back: $(cat /stkpl/.env), $(pl_tags), $(grep '^pending_\|^changed_' /st/status)"
# a stop right after the restart: the planner started with OpenMower when that's looked at again
pf_fresh
echo 'openmower latest' > "$CONF"
(
  real
  seen() { exit 9; }
  update_openmower
)
[ -n "$(get pending_openmower)" ] && [ -n "$(get pending_planner)" ] || bad "first: nothing pending after a stop: $(grep '^pending_' /st/status)"
box_at pl sha256:pl r/pl:edge
box_at om sha256:om r/om:edge
: > /fake/calls
(real && settle)
[ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(get openmower_running | cut -d' ' -f1)" = latest ] && [ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(id om)" = sha256:new ] && [ "$(id pl)" = sha256:b1 ] &&
  [ "$(first 'compose om up -d')" -lt "$(first 'compose pl up -d')" ] && [ "$(first 'compose pl up -d')" -lt "$(first '^seen openmower')" ] &&
  ! grep -q '^pending_\|^changed_' /st/status || bad "first: not settled: $(get openmower), $(get planner), runs $(id om) $(id pl)"
# (and back when it doesn't run then)
pf_fresh
echo 'openmower latest' > "$CONF"
(
  real
  seen() { exit 9; }
  update_openmower
)
echo sha256:new > /fake/nostart
(real && settle)
[ "$(get openmower | cut -d' ' -f1)" = rolled_back ] && [ "$(get planner)" = rolled_back ] && [ "$(id om)" = sha256:om ] && [ "$(id pl)" = sha256:pl ] &&
  [ "$(cat /stkpl/.env)" = 'OPENMOWER_VERSION="edge"' ] && ! grep -q '^pending_\|^changed_' /st/status ||
  bad "first: not back after a stop: $(get openmower), $(get planner), runs $(id om) $(id pl)"
# without OM_PLANNER=external as before: built after OpenMower runs
pf_fresh
rm /fake/external
(real && update_openmower)
[ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(first 'compose om up -d')" -lt "$(first 'compose pl .* build svc')" ] ||
  bad "first: built first without OM_PLANNER=external: $(grep '^compose' /fake/calls | tr '\n' '|')"
# (cut short there: built after OpenMower is seen running, also one the updater never built before)
for w in sha256:om ""; do
  pf_fresh
  rm /fake/external
  status planner_base_id $w
  (
    real
    seen() { exit 9; }
    update_openmower
  )
  [ -n "$(get pending_openmower)" ] && [ "$(id pl)" = sha256:pl ] || bad "after: not cut short: $(grep '^pending_' /st/status), $(id pl)"
  (real && settle)
  [ "$(get openmower | cut -d' ' -f1)" = updated ] && [ "$(get planner | cut -d' ' -f1)" = updated ] && [ "$(id pl)" = sha256:b1 ] && [ "$(get planner_base_id)" = sha256:new ] ||
    bad "after a stop: the planner built on '$w' isn't built again: $(get openmower), $(get planner), runs $(id pl)"
done
# its VERSION read once: one that can't be read a moment later isn't taken for edge
nk_fresh
box_at om sha256:loc r/om:mine
rm -f /fake/omv /fake/asked
(
  om_version() {
    n=$(($(cat /fake/omv 2> /dev/null || echo 0) + 1)) && echo "$n" > /fake/omv
    [ "$n" -gt 1 ] || echo mine
  }
  remote_digest() { echo "$1" >> /fake/asked; }
  update_openmower
)
[ "$(cat /fake/asked 2> /dev/null)" = r/om:mine ] && [ "$(get openmower)" = "error registry" ] && grep -q '^VERSION="edge"$' /stk/.env ||
  bad "its VERSION not read once: asked for $(cat /fake/asked 2> /dev/null), $(get openmower)"
# MowBite's schedule held on while a new version is waited for: its hold sent anew every two minutes and when the clock
# was set meanwhile, each time for HOLD_FOR from then. (the updater's own hold, the broker a function)
(
  eval "$(grep '^hold_pub() {' /r/updater.sh)"
  eval "$(sed -n '/^hold() {/,/^}/p; /^rehold() {/,/^}/p; /^hold_on() {/,/^}/p; /^unhold() {/,/^}/p; /^seen() {/,/^}/p' /r/updater.sh)"
  os_host() { false; }
  om_brokers() { echo "h|1||own|"; }
  on_broker() { echo "$*" >> /fake/pub; [ ! -e /fake/pub_fail ]; }
  now() { cat /fake/now; }
  up() { cat /fake/up; }
  sleep() { echo $(($(cat /fake/now) + $1)) > /fake/now; echo $(($(cat /fake/up) + $1)) > /fake/up; }
  box() { echo c1; }
  check_of() { echo up; }
  kind() { echo openmower; }
  progress() { :; }
  image_of() { echo sha256:other; }
  untils() { sed -n 's/.*"until":\([0-9]*\).*/\1/p' /fake/pub | tr '\n' ' '; }
  HOLD_WAIT=0 HOLD_FOR=1500 held=
  rm -f /fake/pub /fake/pub_fail
  echo 1000 > /fake/now
  echo 0 > /fake/up
  hold x && seen x sha256:new
  [ "$(untils)" = "2500 2630 2760 " ] || bad "hold: not held on while it waits: $(untils)"
  : > /fake/pub
  echo 9000 > /fake/now
  hold_on
  [ "$(untils)" = "10500 " ] || bad "hold: not anew with the clock set forward: $(untils)"
  echo 100 > /fake/now
  hold_on
  [ "$(untils)" = "10500 1600 " ] || bad "hold: not anew with the clock set back: $(untils)"
  hold_on
  echo 150 > /fake/now
  rehold
  [ "$(untils)" = "10500 1600 1650 " ] || bad "hold: not for its whole time again after a restart: $(untils)"
  # (one that didn't get there is sent again the next time)
  : > /fake/pub
  : > /fake/pub_fail
  echo 400 > /fake/now
  hold_on
  rm /fake/pub_fail
  echo 410 > /fake/now
  hold_on
  hold_on
  [ "$(untils)" = "1900 1910 " ] || bad "hold: one that failed not sent again: $(untils)"
  unhold
  : > /fake/pub
  echo 9000 > /fake/now
  hold_on
  [ ! -s /fake/pub ] || bad "hold: sent without one held: $(cat /fake/pub)"
  exit "$fails"
) || fails=$?
# the version line of an image by when it was made for this machine's platform: an arm64 one made a minute before the
# amd64 one of the same release is in that release's line
mkdir -p /fake/bx
cat > /fake/bx/docker << 'BX'
#!/bin/sh
[ "$1" = buildx ] || exec /fake/bin/docker "$@"
case "$*" in
*'linux/arm64'*) echo '"2026-11-21T15:23:06.795290945Z"' ;;
*'linux/amd64'*) echo '"2026-11-21T15:23:49.937056587Z"' ;;
esac
BX
chmod +x /fake/bx/docker
(
  # shellcheck disable=SC2030
  PATH=/fake/bx:$PATH
  arch() { echo arm64; }
  om_lines() { printf '1.4 2026-09-03T10:00:00\n1.5 %s\n' "$(made_there r/om:1.5.0)"; }
  made_here() { echo 2026-11-21T15:23:06; }
  image_of() { echo sha256:om; }
  [ "$(made_there r/om:1.5.0)" = 2026-11-21T15:23:06 ] || bad "the time of an image not for this machine's platform: $(made_there r/om:1.5.0)"
  check_om_line r/om:1.5.0 r/om:edge
  [ -z "$(get openmower_line)" ] || bad "an image of a release in the line before it: $(get openmower_line)"
  # (an image for one platform only, made here: its time with an offset)
  cat > /fake/bx/docker << 'BX'
#!/bin/sh
case "$*" in *linux/*) exit 1 ;; esac
echo '"2026-12-20T12:30:10.680313998+01:00"'
BX
  [ "$(made_there r/om:f1)" = 2026-12-20T11:30:10 ] || bad "the time of an image for one platform with an offset: $(made_there r/om:f1)"
  exit "$fails"
) || fails=$((fails + $?))
rm -rf /fake/bx
status openmower_line
fi

if on firmware; then
# --- OpenMower with the board's firmware ---
# asked for: both loaded first, OpenMower and the planner stopped, the firmware on,
# both started, and seen with the board answering. else both back. never by itself
(
  real
  # (the planner's look as above, OpenMower's as the updater does it)
  eval "$(sed -n '/^seen() {/,/^}/p' /r/updater.sh | sed '1s/seen/om_seen/')"
  seen() {
    if [ "$1" = openmower ]; then om_seen "$@"; else [ "$(id pl)" = "$2" ] && running pl && running om; fi
  }
  sleep() { :; }
  up() { n=$(($(cat /fake/up) + 5)) && echo "$n" > /fake/up && echo "$n"; }
  # (sha256:new runs with v1.6.1 on the board, the one before with v1.5.0)
  fits() { case $(id om):$(cat /fake/board) in sha256:new:v1.6.1 | sha256:om:v1.5.0) return 0 ;; esac; return 1; }
  mower() { if ! running om || { [ -e /fake/external ] && ! running pl; }; then echo "0 unknown"; elif fits; then cat /fake/mower; else echo "0 IDLE"; fi; }
  board_on() { running om && [ "$(cat /fake/board)" != none ]; }
  fw_blocked() { [ "$(cat /fake/board)" != none ] || return 2; ! fits; }
  om_other_fw() { [ "$(cat /fake/board)" = v1.5.0 ]; }
  fw_pick() { [ ! -e /fake/fw_none ] && echo v1.6.1 v1.5.0; }
  fw_load() {
    echo "load $*" >> /fake/calls
    [ ! -e /fake/fw_away ] || return 1
    mkdir -p "$STATE/fw" && for t; do echo "$t" > "$STATE/fw/$t.bin"; done
  }
  fw_fresh() {
    pf_fresh
    echo 0 > /fake/up
    echo v1.5.0 > /fake/board
    : > /fake/flash
    rm -f /fake/fw_none /fake/fw_away
    BOTH=1 fw_next=
  }
  clean() { ! grep -q '^pending_\|^changed_\|^openmower_fw_put' /st/status && [ ! -e /st/fw ]; }
  old_runs() { [ "$(id om)" = sha256:om ] && running om && [ "$(id pl)" = sha256:pl ] && running pl && [ "$(cat /fake/board)" = v1.5.0 ]; }
  new_runs() { [ "$(id om)" = sha256:new ] && running om && [ "$(id pl)" = sha256:b1 ] && running pl && [ "$(cat /fake/board)" = v1.6.1 ]; }
  now_is() { echo "$(get openmower), runs $(id om) $(id pl), board $(cat /fake/board), $(grep '^flash\|^load\|^stop\|^compose' /fake/calls | tr '\n' '|')"; }

  fw_fresh
  update_openmower
  [ "$(get openmower | cut -d' ' -f1,3,4)" = "updated edge v1.6.1" ] && new_runs && clean || bad "both: not updated: $(now_is)"
  [ -z "$(get openmower_prev)" ] || bad "both: a way back that needs the old firmware: $(get openmower_prev)"
  [ "$(grep '^flash' /fake/calls)" = "flash v1.6.1.bin om exited pl exited" ] && [ "$(first '^load v1.6.1 v1.5.0')" -lt "$(first '^stop')" ] &&
    [ "$(first 'compose pl .* build svc')" -lt "$(first '^stop')" ] && [ "$(first '^hold')" -lt "$(first '^stop')" ] && [ "$(first '^flash')" -lt "$(first 'compose om up -d')" ] ||
    bad "both: not in its order: $(now_is)"
  # (not asked for with its firmware: as before)
  for w in night request; do
    fw_fresh
    BOTH='' WHY=$w update_openmower
    [ "$(get openmower)" = "error firmware" ] && ! called '^flash\|^stop\|^load' && old_runs || bad "both: $w without asking for it: $(now_is)"
  done
  # (left out before: again when asked)
  fw_fresh
  status openmower_failed sha256:new sha256:dnew
  update_openmower
  new_runs || bad "both: one left out before, asked for: $(now_is)"
  # nothing stopped without all of it there, or with the mower out of the dock last
  fw_fresh
  : > /fake/fw_none
  update_openmower
  [ "$(get openmower)" = "error fw_none" ] && ! called '^stop\|^compose' && clean && old_runs || bad "both: no firmware known: $(now_is)"
  fw_fresh
  : > /fake/fw_away
  update_openmower
  [ "$(get openmower)" = "error fw_load" ] && ! called '^stop\|^compose' && clean && old_runs || bad "both: a firmware not loaded: $(now_is)"
  fw_fresh
  echo 100 > /fake/free
  update_openmower
  [ "$(get openmower | cut -d' ' -f1)" = nospace ] && [ "$(get openmower_nokeep)" = "no room 2029 700" ] && ! called '^stop\|^compose\|^load' && old_runs || bad "both: no room: $(now_is)"
  # shellcheck disable=SC2030
  (
    keep_data() { echo "0 IDLE" > /fake/mower; }
    fw_fresh
    update_openmower
    ! called '^stop\|^flash' && clean && old_runs || bad "both: out of the dock last: $(now_is)"
    exit "$fails"
  ) || fails=$((fails + $?))
  # a try that fails: again, and none after three. the board not found keeps its firmware
  fw_fresh
  printf '1\n1\n' > /fake/flash
  update_openmower
  new_runs && clean && [ "$(grep -c '^flash v1.6.1' /fake/calls)" = 3 ] || bad "both: the third try: $(now_is)"
  fw_fresh
  printf '2\n2\n2\n' > /fake/flash
  update_openmower
  [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean && [ "$(grep -c '^flash' /fake/calls)" = 3 ] || bad "both: no board found: $(now_is)"
  fw_fresh
  printf '1\n1\n1\n' > /fake/flash
  update_openmower
  [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean && [ "$(grep -c '^flash v1.5.0' /fake/calls)" = 1 ] || bad "both: its firmware never on: $(now_is)"
  # (found once and cut short, not found after: the board has none)
  fw_fresh
  printf '1\n2\n2\n' > /fake/flash
  update_openmower
  [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean || bad "both: cut short, then no board found: $(now_is)"
  # sent, but the board doesn't run it, or OpenMower doesn't: both back
  fw_fresh
  echo 3 > /fake/flash
  update_openmower
  new_runs && clean && [ "$(grep -c '^flash v1.6.1' /fake/calls)" = 2 ] || bad "both: sent, but not running, again: $(now_is)"
  fw_fresh
  printf '3\n3\n3\n' > /fake/flash
  update_openmower
  [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean || bad "both: sent, but never running: $(now_is)"
  (
    board_on() { [ "$(id om)" = sha256:om ]; }
    fw_blocked() { return 2; }
    fw_fresh
    update_openmower
    [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean || bad "both: OpenMower without an answer from the board: $(now_is)"
    exit "$fails"
  ) || fails=$((fails + $?))
  (
    fits() { [ "$(id om):$(cat /fake/board)" = sha256:om:v1.5.0 ]; }
    fw_fresh
    update_openmower
    [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean && [ -z "$(get openmower_fw)" ] || bad "both: the new one doesn't run: $(now_is)"
    exit "$fails"
  ) || fails=$((fails + $?))
  # the way back fails too: noted for its card, no update until it's on again by hand
  fw_fresh
  printf '1\n1\n1\n1\n1\n1\n' > /fake/flash
  update_openmower
  [ "$(get openmower)" = "error fw" ] && [ "$(get openmower_fw_put)" = "old v1.6.1 v1.5.0" ] && [ "$(id om)" = sha256:om ] && [ -z "$(get pending_openmower)" ] && ! fw_due ||
    bad "both: neither firmware on: $(now_is), $(get openmower_fw_put)"
  : > /fake/calls
  update_openmower
  ! called '^stop\|^compose\|^flash' || bad "both: updated with no firmware on the board: $(now_is)"
  printf '1\n1\n1\n' > /fake/flash
  fw_again
  [ "$(get openmower)" = "error fw" ] && [ -n "$(get openmower_fw_put)" ] || bad "both: by hand, failed: $(now_is)"
  fw_found
  [ -n "$(get openmower_fw_put)" ] || bad "both: no firmware on the board, but taken for one"
  rm -rf /st/fw
  fw_again
  [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean && called '^load v1.5.0$' || bad "both: by hand: $(now_is)"
  : > /fake/calls
  fw_again
  ! called '^stop\|^flash' || bad "both: by hand with nothing to do: $(now_is)"
  # (put on in a terminal: seen at the next look)
  fw_fresh
  status openmower_fw_put old v1.6.1 v1.5.0
  outcome openmower error fw
  fw_found
  [ "$(get openmower)" = "rolled_back both" ] && clean || bad "both: put on in a terminal, but: $(now_is), $(get openmower_fw_put)"
  # the power gone in the middle, on the way there and on the way back: on from there, the mower isn't in the dock for anyone
  half() {
    fw_fresh
    fw_send() { echo cut; exit 9; }
    (update_openmower) > /dev/null
    eval "$(sed -n '/^fw_send() {/,/^}/p' /r/updater.sh)"
    echo none > /fake/board
    : > /fake/calls
  }
  half
  [ "$(mower)" = "0 unknown" ] && [ "$(get openmower_fw_put)" = "new v1.6.1 v1.5.0" ] && fw_due || bad "both: cut short, not noted: $(get openmower_fw_put)"
  settle
  [ "$(get openmower | cut -d' ' -f1,3,4)" = "updated edge v1.6.1" ] && new_runs && clean && ! fw_due || bad "both: on after it was cut short: $(now_is)"
  [ -z "$(get openmower_prev)" ] || bad "both: on after it was cut short, a way back that needs the old firmware: $(get openmower_prev)"
  half
  printf '1\n1\n1\n' > /fake/flash
  settle
  [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean || bad "both: cut short, then back: $(now_is)"
  half
  status openmower_fw_put old v1.6.1 v1.5.0
  settle
  [ "$(get openmower)" = "rolled_back both" ] && old_runs && clean && ! called '^flash v1.6.1' || bad "both: cut short on the way back: $(now_is)"
  # (not once more when it's on and answers)
  half
  echo v1.6.1 > /fake/board
  compose 1 om up -d svc
  settle
  [ "$(get openmower | cut -d' ' -f1,3,4)" = "updated edge v1.6.1" ] && new_runs && clean && ! called '^flash' || bad "both: on already, put on once more: $(now_is)"
  # (started by hand and out of the dock meanwhile: later)
  half
  status openmower_fw_put old v1.6.1 v1.5.0
  echo v1.6.1 > /fake/board
  compose 1 om up -d svc
  echo "0 IDLE" > /fake/mower
  : > /fake/calls
  settle
  ! called '^flash\|^stop' && [ -n "$(get pending_openmower)" ] || bad "both: out of the dock: $(now_is)"
  # no room for both versions: the one that runs deleted first, its firmware with it. both firmwares here and the board
  # found before anything is deleted, the board only touched once the new version is here
  nkfw_fresh() {
    fw_fresh
    echo 1500 > /fake/free
    echo "$FW_BOOT sha256:tool -" >> /fake/refs
    update_openmower
    : > /fake/calls
    BOTH=
  }
  nk_clean() { clean && ! grep -q '^nokeep_\|^gone_\|^openmower_missing' /st/status; }
  # (the planner a build of its own by then)
  back_runs() { [ "$(id om)" = sha256:om ] && running om && running pl && [ "$(get planner_base_id)" = sha256:om ] && [ "$(cat /fake/board)" = v1.5.0 ]; }
  nk_is() { echo "$(now_is), $(grep '^nokeep_\|^openmower_fw_put\|^openmower_missing' /st/status | tr '\n' '|')"; }
  # (OpenMower deleted, its download failed)
  nkfw_missing() { nkfw_fresh; : > /fake/pull_fail; run nokeep_both openmower; rm /fake/pull_fail; }
  nkfw_fresh
  [ "$(get openmower | cut -d' ' -f1)" = nospace ] && [ "$(get openmower_nokeep)" = "yes 201 planner r/om:edge,r/pl:edge r/pl:before-1 v1.6.1 v1.5.0" ] && old_runs && clean ||
    bad "both, no copy: not offered: $(get openmower_nokeep), $(nk_is)"
  run nokeep_both openmower
  [ "$(get openmower | cut -d' ' -f1,3,4)" = "updated edge v1.6.1" ] && new_runs && nk_clean || bad "both, no copy: not updated: $(nk_is)"
  [ -z "$(get openmower_prev)" ] || bad "both, no copy: a way back that needs the old firmware: $(get openmower_prev)"
  called '^load v1.6.1 v1.5.0' && [ "$(first '^load')" -lt "$(first 'compose om rm')" ] && [ "$(first 'compose om rm')" -lt "$(first '^rmi r/om:edge')" ] &&
    [ "$(first '^pull r/om:edge')" -lt "$(first '^flash v1.6.1')" ] && [ "$(first '^flash')" -lt "$(first 'compose pl .* build svc')" ] && [ "$(first '^flash')" -lt "$(first 'compose om up -d')" ] &&
    [ "$(grep -c '^flash' /fake/calls)" = 1 ] || bad "both, no copy: not in its order: $(grep '^load\|^compose\|^rmi\|^pull\|^flash' /fake/calls | tr '\n' '|')"
  # (asked for without the firmware, as an app does that doesn't know of it, or a version that needs it since: nothing)
  nkfw_fresh
  run nokeep openmower
  [ "$(get openmower)" = "error firmware" ] && old_runs && ! called '^flash\|^load\|^compose' || bad "both, no copy: the firmware without asking for it: $(nk_is)"
  # nothing deleted without the firmwares, or when the board isn't found with OpenMower gone
  nkfw_fresh
  : > /fake/fw_away
  run nokeep_both openmower
  [ "$(get openmower)" = "error fw_load" ] && old_runs && nk_clean && ! called '^compose\|^rmi r/' || bad "both, no copy: a firmware not loaded: $(nk_is)"
  (
    fw_answers() { return 1; }
    nkfw_fresh
    run nokeep_both openmower
    [ "$(get openmower)" = "error fw_board" ] && old_runs && nk_clean && ! called '^rmi r/\|^flash\|^pull' || bad "both, no copy: the board not found: $(nk_is)"
    # (OpenMower not waited for before the planner is there again)
    [ "$(cat /fake/up)" -lt 120 ] || bad "both, no copy: the board not found, $(cat /fake/up) s until all ran again"
    exit "$fails"
  ) || fails=$((fails + $?))
  # the download fails: the board has its firmware, on with the next try
  nkfw_missing
  [ "$(get openmower)" = "error missing" ] && [ "$(get nokeep_fw)" = "old v1.6.1 v1.5.0" ] && [ -z "$(get openmower_fw_put)" ] && ! called '^flash' ||
    bad "both, no copy: no download: $(nk_is)"
  run again openmower
  [ "$(get openmower | cut -d' ' -f1,3,4)" = "updated edge v1.6.1" ] && new_runs && nk_clean || bad "both, no copy: after a download that failed: $(nk_is)"
  # (the version before started by hand meanwhile: its firmware is on the board already)
  nkfw_missing
  pull_image "$(get nokeep_openmower | cut -d' ' -f3)"
  echo "r/om:edge sha256:om r/om@sha256:dom" >> /fake/refs
  compose 1 om up -d svc
  run again openmower
  [ "$(get openmower)" = "rolled_back hand" ] && back_runs && nk_clean && ! called '^flash' || bad "both, no copy: the version before by hand: $(nk_is)"
  # (the new one started by hand: its firmware on then, OpenMower stopped for it)
  nkfw_missing
  pull_image r/om:edge
  compose 1 om up -d svc
  run again openmower
  [ "$(get openmower | cut -d' ' -f1,3,4)" = "updated edge v1.6.1" ] && new_runs && nk_clean && [ "$(grep '^flash' /fake/calls | cut -d' ' -f1-4)" = "flash v1.6.1.bin om exited" ] ||
    bad "both, no copy: the new one by hand: $(nk_is)"
  # the firmware doesn't go on, or the new version doesn't run: the version before from its registry, then its firmware
  nkfw_fresh
  printf '1\n1\n1\n' > /fake/flash
  run nokeep_both openmower
  [ "$(get openmower)" = "rolled_back both" ] && back_runs && nk_clean && [ "$(first '^pull r/om@')" -lt "$(first '^flash v1.5.0')" ] && [ "$(get openmower_failed | cut -d' ' -f1)" = sha256:new ] ||
    bad "both, no copy: its firmware never on: $(nk_is)"
  nkfw_fresh
  printf '2\n2\n2\n' > /fake/flash
  run nokeep_both openmower
  [ "$(get openmower)" = "rolled_back both" ] && back_runs && nk_clean && ! called '^flash v1.5.0' || bad "both, no copy: no board found: $(nk_is)"
  (
    fits() { [ "$(id om):$(cat /fake/board)" = sha256:om:v1.5.0 ]; }
    nkfw_fresh
    run nokeep_both openmower
    [ "$(get openmower)" = "rolled_back both" ] && back_runs && nk_clean && [ -z "$(get openmower_fw)" ] || bad "both, no copy: the new one doesn't run: $(nk_is)"
    exit "$fails"
  ) || fails=$((fails + $?))
  # (no internet on the way back: noted what the board has, not said as lost while it goes on, on with the next try)
  nkfw_fresh
  printf '1\n1\n1\n' > /fake/flash
  : > /fake/back_fail
  run nokeep_both openmower
  rm /fake/back_fail
  [ "$(get openmower)" = "error missing" ] && [ "$(get nokeep_fw)" = "none v1.6.1 v1.5.0" ] && [ -z "$(get openmower_fw_put)" ] || bad "both, no copy: back without internet: $(nk_is)"
  run again openmower
  [ "$(get openmower)" = "rolled_back both" ] && back_runs && nk_clean || bad "both, no copy: back once there's internet: $(nk_is)"
  # neither firmware goes on, the planner without an answer then either
  nkfw_lost() {
    nkfw_fresh
    printf '1\n1\n1\n1\n1\n1\n' > /fake/flash
    (
      seen() { if [ "$1" = openmower ]; then om_seen "$@"; else [ "$(cat /fake/board)" != none ]; fi; }
      run nokeep_both openmower
    )
  }
  # neither firmware on: OpenMower there again and its card says it, once more by hand, the planner kept
  nkfw_lost
  [ "$(get openmower)" = "error fw" ] && [ "$(get openmower_fw_put)" = "old v1.6.1 v1.5.0" ] && [ -z "$(get nokeep_openmower)$(get nokeep_fw)$(noted)" ] &&
    [ "$(id om)" = sha256:om ] && running pl && [ -e /st/fw/v1.5.0.bin ] || bad "both, no copy: neither firmware on: $(nk_is)"
  fw_again
  [ "$(get openmower)" = "rolled_back both" ] && back_runs && nk_clean || bad "both, no copy: by hand: $(nk_is)"
  # (the power gone while it goes on by hand: OpenMower and the planner on again as before, once more does it)
  nkfw_lost
  ( fw_send() { exit 9; }; fw_again ) > /dev/null 2>&1
  ! running om && ! running pl || bad "both, no copy: by hand, not stopped for it: $(nk_is)"
  left_names
  left_off
  running om && running pl && [ -z "$(get stopping)" ] && [ "$(get openmower_fw_put)" = "old v1.6.1 v1.5.0" ] || bad "both, no copy: by hand, cut short: $(nk_is), stopping $(get stopping)"
  fw_again
  [ "$(get openmower)" = "rolled_back both" ] && back_runs && nk_clean || bad "both, no copy: by hand after that: $(nk_is)"
  # the power gone: while the new firmware goes on, right after it, and while the one before does. on from there
  nk_cut() {
    nkfw_fresh
    ( eval "$1() { exit 9; }"; run nokeep_both openmower ) > /dev/null 2>&1
    [ "$1" != fw_send ] || echo none > /fake/board
    : > /fake/calls
  }
  nk_cut fw_send
  [ "$(get nokeep_fw)" = "none v1.6.1 v1.5.0" ] && nokeep_busy && ! fw_due || bad "both, no copy: cut short, not noted: $(nk_is)"
  run start openmower
  [ "$(get openmower | cut -d' ' -f1,3,4)" = "updated edge v1.6.1" ] && new_runs && nk_clean && called '^flash v1.6.1' || bad "both, no copy: on after it was cut short: $(nk_is)"
  nk_cut nokeep_build
  [ "$(get nokeep_fw)" = "new v1.6.1 v1.5.0" ] || bad "both, no copy: its firmware on, not noted: $(nk_is)"
  run start openmower
  new_runs && nk_clean && ! called '^flash' || bad "both, no copy: on already, put on once more: $(nk_is)"
  nk_cut fw_send
  status nokeep_openmower back "$(get nokeep_openmower | cut -d' ' -f2-5)" sha256:new
  run start openmower
  [ "$(get openmower)" = "rolled_back both" ] && back_runs && nk_clean && ! called '^flash v1.6.1' || bad "both, no copy: cut short on the way back: $(nk_is)"
  rm -f /fake/flash /fake/board /fake/up
  exit "$fails"
) || fails=$((fails + $?))
# which firmware fits: the newest one with the same services as the new version, and as the one that runs. downloaded
# only with the checksum github says
(
  sums="$(printf new | sha256sum | cut -d' ' -f1) $(printf old | sha256sum | cut -d' ' -f1)"
  rel() { printf '{"url": "https://api.github.com/x", "tag_name": "%s", "name": "a, \\"tag_name\\": \\"v9.9.9\\"", "draft": false, "prerelease": %s, "assets": [{"name": "f.zip", "size": 1, "digest": "sha256:%s", "browser_download_url": "https://github.com/xtech/fw-openmower-v2/releases/download/%s/f.zip"}], "body": "x"}' "$1" "$2" "$3" "$1"; }
  releases() {
    # shellcheck disable=SC2086
    set -- $sums
    printf '[%s,%s,%s,%s,%s]' "$(rel v1.7.0 true "$1")" "$(rel v1.6.0 false "$1")" "$(rel v1.6.1 false "$1")" "$(rel v1.5.0 false "$2")" "$(rel v1.10.0 false "$2")"
  }
  wget() {
    o=
    while [ $# -gt 0 ]; do case $1 in -O) o=$2 && shift ;; http*) u=$1 ;; esac; shift; done
    case $u in
    */releases"?"*) if [ -e /fake/pretty ]; then releases | sed 's/, "/,\n    "/g; s/{"/{\n    "/g; s/}/\n  }/g'; else releases | sed 's/": /":/g'; fi ;;
    */v1.6.1/f.zip) printf new > "$o" ;;
    */v1.5.0/f.zip) printf old > "$o" ;;
    *) return 1 ;;
    esac
  }
  unzip() { [ "$1 $3" = "-p openmower-firmware.bin" ] && head -c "$(cat /fake/size)" /dev/zero; }
  om_made_for() { printf 'EmergencyService:2\nMowerService:3\n'; }
  om_services() { printf 'BmsService:1\nMowerService:2\nEmergencyService:2\n'; }
  services_at() { echo "$2" >> /fake/asked; case $2 in v1.6.*) printf 'EmergencyService:2\nMowerService:3\n' ;; v1.5.0) printf 'EmergencyService:2\nMowerService:2\n' ;; *) return 1 ;; esac; }
  echo 200000 > /fake/size
  for w in '' pretty; do
    rm -f /fake/pretty
    [ -z "$w" ] || : > /fake/pretty
    [ "$(fw_releases | cut -d' ' -f1 | tr '\n' ' ')" = "v1.10.0 v1.6.1 v1.6.0 v1.5.0 " ] || bad "firmware: its releases (${w:-short}): $(fw_releases | tr '\n' '|')"
    [ "$(fw_pick r/om:edge)" = "v1.6.1 v1.5.0" ] || bad "firmware: the ones that fit (${w:-short}): $(fw_pick r/om:edge)"
  done
  fw_load v1.6.1 v1.5.0 && [ -s /st/fw/v1.6.1.bin ] && [ -s /st/fw/v1.5.0.bin ] || bad "firmware: not downloaded"
  echo 10 > /fake/size
  ! fw_load v1.6.1 || bad "firmware: an empty one taken"
  echo 200000 > /fake/size
  sums="$(printf other | sha256sum | cut -d' ' -f1) ${sums#* }"
  ! fw_load v1.6.1 v1.5.0 || bad "firmware: another checksum taken"
  om_made_for() { printf 'EmergencyService:3\n'; }
  ! fw_pick r/om:edge || bad "firmware: one that doesn't fit: $(fw_pick r/om:edge)"
  # (each release's services asked once, one without an answer again)
  [ "$(grep -cx v1.6.1 /fake/asked)" = 1 ] && [ "$(grep -cx v1.10.0 /fake/asked)" -gt 1 ] || bad "firmware: its services asked: $(sort /fake/asked | uniq -c | tr '\n' '|')"
  rm -rf /fake/pretty /fake/size /fake/asked /st/fw /st/fw_services
  exit "$fails"
) || fails=$((fails + $?))
# whether OpenMower's new version fits the board's firmware: the services its source names against those of the one that
# runs. asked once for both, nothing downloaded when they differ. no telling, or the motors off for the firmware already
# (the board has another one than the services that run): as before
(
  mkdir -p /fake/bx
  cat > /fake/bx/docker << 'BX'
#!/bin/sh
[ "$1" != exec ] || { printf 'A=1\0HARDWARE_PLATFORM=%s\0B=2\0' "$(cat /fake/bx/platform)"; exit; }
echo "$*" >> /fake/bx/calls
cat /fake/bx/prov 2> /dev/null
BX
  echo 2 > /fake/bx/platform
  chmod +x /fake/bx/docker
  # shellcheck disable=SC2030,SC2031
  PATH=/fake/bx:$PATH
  sha=$(printf '%040d' 1)
  def=$(printf '%040d' 2)
  image_of() { echo sha256:ran; }
  fw_blocked() { [ -e /fake/bx/blocked ]; }
  # shellcheck disable=SC2086
  om_services() { printf '%s\n' $OS_SERVICES BmsService:9; }
  wget() {
    for u in "$@"; do :; done
    echo "$u" >> /fake/bx/calls
    case $u in
    */repos/x/om/contents/services"?ref=$sha") echo "{\"html_url\": \"https://github.com/y/defs/tree/$def\"}" ;;
    */y/defs/$def/*_service.json)
      u=${u##*/}
      for s in $OS_SERVICES; do
        [ "$(echo "${s%Service:*}" | sed 's/\(.\)\([A-Z]\)/\1_\2/g' | tr '[:upper:]' '[:lower:]')_service.json" = "$u" ] || continue
        v=${s#*:}
        [ "$u" != "$(cat /fake/bx/newer 2> /dev/null)" ] || v=7
        printf '{\n "type": "%s",\n "version": %s\n}\n' "${s%:*}" "$v"
      done
      ;;
    esac
  }
  prov() { printf '{"linux/arm64":{"metadata":{"vcs":{"revision":"%s","source":"https://github.com/x/om"}}}}\n' "$sha" > /fake/bx/prov; }
  prov
  ! om_other_fw r/om:edge sha256:n1 && [ "$(get openmower_needs)" = "sha256:n1 sha256:ran no" ] || bad "firmware: the same services, but: $(get openmower_needs)"
  echo mower_service.json > /fake/bx/newer
  ! om_other_fw r/om:edge sha256:n1 || bad "firmware: asked again for the same version"
  om_other_fw r/om:edge sha256:n2 && [ "$(get openmower_needs)" = "sha256:n2 sha256:ran yes" ] || bad "firmware: another service not seen: $(get openmower_needs)"
  : > /fake/bx/calls
  om_other_fw r/om:edge sha256:n2 && [ ! -s /fake/bx/calls ] || bad "firmware: looked up again: $(head -n2 /fake/bx/calls)"
  : > /fake/bx/blocked
  ! om_other_fw r/om:edge sha256:n2 && [ -z "$(get openmower_needs)" ] || bad "firmware: the board has it already, but: $(get openmower_needs)"
  ! om_other_fw r/om:edge sha256:n5 && [ -z "$(get openmower_needs)" ] || bad "firmware: compared while the motors are off for it: $(get openmower_needs)"
  rm /fake/bx/blocked
  # (v1 hardware has the same image and none of this firmware)
  om_other_fw r/om:edge sha256:n6 || bad "firmware: v2 hardware, another service not seen"
  echo 1 > /fake/bx/platform
  ! om_other_fw r/om:edge sha256:n6 && [ -z "$(get openmower_needs)" ] || bad "firmware: v1 hardware, still kept from it: $(get openmower_needs)"
  ! om_other_fw r/om:edge sha256:n7 && [ -z "$(get openmower_needs)" ] || bad "firmware: v1 hardware, but: $(get openmower_needs)"
  ! om_fw_differs r/om:edge || bad "firmware: v1 hardware, no way back"
  echo 2 > /fake/bx/platform
  rm /fake/bx/prov
  ! om_other_fw r/om:edge sha256:n3 && [ -z "$(get openmower_needs)" ] || bad "firmware: no telling, but: $(get openmower_needs)"
  prov
  om_services() { :; }
  ! om_other_fw r/om:edge sha256:n4 && [ -z "$(get openmower_needs)" ] || bad "firmware: without the services that run: $(get openmower_needs)"
  exit "$fails"
) || fails=$((fails + $?))
rm -rf /fake/bx
status openmower_needs
fi
fi

if on os; then
# --- MowBite OS instead of OpenMower ---
# (OpenMower om r/om:edge of 5.8 GB with its broker omq in its stack, the planner pl built on it, MowBite mb. the OS's
# image r/os:t1 of 230 MB packed, its stack's files in /fake/osimg, its compose as a function: config says the targets
# in /fake/os_targets, up makes mowbite-os and mowbite-mosquitto. the broker answers while a mosquitto runs, robot_state
# is /fake/state, the clock goes on 5 s each look)
PLANNER=pl
PRUNE=0
OS_REPO=r/os
C1=1111111111111111111111111111111111111111
mkdir -p /stacks /fake/osimg
printf 'name: mbt-os\nservices: {}\n' > /fake/osimg/nx60i.compose.yaml
echo 'listener 1883' > /fake/osimg/mosquitto.conf
printf 'MOWBITE_OS_TAG=\nMOWBITE_DATUM_LAT=\nTZ=Europe/Berlin\nMOWBITE_DATA_DIR=/d/os\nMOWBITE_JOURNAL_DIR=/d/journal\n' > /fake/osimg/env.example
OS_REFS='r/om:edge sha256:om r/om@sha256:dom
r/pl:edge sha256:pl -
eclipse-mosquitto:2 sha256:mq -
eclipse-mosquitto:2.0.22 sha256:mq2 -
r/mowbite:latest sha256:mb r/mowbite@sha256:dmb'
TARGETS='      - type: bind
        target: /import/openmower/ros
        read_only: true
      - type: bind
        target: /import/openmower/params
        read_only: true
      - type: bind
        target: /export'
os_fresh() {
  fresh
  rm -rf /fake/c/pl /fake/c/omq /fake/c/mowbite-os /fake/c/mowbite-mosquitto /stacks/* /fake/os_* /fake/up_fail /fake/pull_fail \
    /fake/reg_gone /fake/reg_down /fake/no_info /fake/foreign /fake/stop_fail /fake/om_nostart /fake/state /fake/sizes /fake/export \
    /fake/external /fake/nostart* /fake/build_fail /fake/gh_down /fake/no_ids /fake/rm_fail_* /fake/no_list /fake/fw_blocked \
    /fake/drain /fake/fw_late /fake/no_fit
  printf '%s\nr/os:t1 sha256:os -\n' "$OS_REFS" > /fake/refs
  printf 'sha256:om l1 l2 l3\nsha256:pl l1 l2 l3 p1\nsha256:mq q1\nsha256:mq2 q2\nsha256:mb m1\nsha256:os o1\n' > /fake/layers
  box_at pl sha256:pl r/pl:edge
  box_at omq sha256:mq eclipse-mosquitto:2
  for c in om omq pl mb; do echo unless-stopped > "/fake/c/$c/policy"; done
  echo proj > /fake/c/om/project
  echo proj > /fake/c/omq/project
  printf '%s\n' "$TARGETS" > /fake/os_targets
  printf 'll/services/gps/datum_lat 53.1\nll/services/gps/datum_long "9.2"\nbackup x\n' > /fake/datum
  echo '{"current_state":"IDLE","is_charging":1,"emergency_reason":0,"battery_percentage":0.8}' > /fake/state
  echo 1 > /fake/os_fw
  echo 5000 > /fake/free
  echo 0 > /fake/up
  echo "os_model nx60i" > "$CONF"
  status os_release os-0123456789ab r/os:t1 nx60i
  mkdir -p "$STATE/os.index" && echo preview > "$STATE/os.index/channel"
  took
  status parts openmower:om:openmower planner:pl:build mowbite:mb:image
  check_room
  : > /fake/calls
  held=
  rebuilt=
  WHY=request MANUAL=1
}
# (the OS's image not here: in its registry only)
os_away() {
  sed -i '/^r\/os:t1 /d' /fake/refs
  sed -i '/^sha256:os /d' /fake/layers
}
# the firmware major from the OS image's labels, here or in its registry
fw_json='{"a":"b","mowbite.xcore.firmware.major":"1","z":"2"}'
(
  # shellcheck disable=SC2032
  timeout() {
    shift
    "$@"
  }
  # (an image for one platform only: no list to pick from)
  # shellcheck disable=SC2032
  docker() { case $* in *linux/*) return 1 ;; *) echo "$fw_json" ;; esac; }
  id_of() { :; }
  [ "$(os_fw_major "$(os_labels x)")" = 1 ] || bad "os: the firmware major not read from the image's labels: $(os_fw_major "$(os_labels x)")"
  id_of() { return 1; }
  # (its registry's answer indented over lines)
  fw_json=$(printf '{\n  "a": "b",\n  "mowbite.xcore.firmware.major": "2"\n}')
  [ "$(os_fw_major "$(os_labels x)")" = 2 ] || bad "os: the firmware major not read from its registry: $(os_fw_major "$(os_labels x)")"
  id_of() { :; }
  for fw_json in '{"mowbite.xcore.firmware.major":""}' null '{"mowbite.xcore.firmware.minor":"1"}' '{"mowbite.xcore.firmware.major":"1a"}'; do
    [ -z "$(os_fw_major "$(os_labels x)")" ] || bad "os: a firmware major from $fw_json: $(os_fw_major "$(os_labels x)")"
  done
  exit "$fails"
) || fails=$?
# the board's services: as OpenMower has them in its image, against the ones the OS's image names or, without a label,
# the ones up to OpenMower 1.5
(
  json() { printf '{"inputs": [{"id": 0, "name": "x", "type": "%s"}],\n "type": "%s",\n "version": %s}\n' "$1" "$2" "$3"; }
  # shellcheck disable=SC2032
  timeout() {
    shift
    "$@"
  }
  mkdir -p /opt/open_mower_ros/services
  # (OpenMower's image with the versions $board of its drive, mower and meta services)
  om() {
    [ -n "$board" ] || return 1
    # shellcheck disable=SC2086
    set -- $board
    json 'double[6]' DiffDriveService "$1" > /opt/open_mower_ros/services/diff_drive_service.json
    json float MowerService "$2" > /opt/open_mower_ros/services/mower_service.json
    json float MetaService "$3" > /opt/open_mower_ros/services/meta_service.json
    for s in Emergency:2 Imu:1 Power:1 Gps:1 Input:1 Sound:2; do json blob "${s%:*}Service" "${s#*:}" > "/opt/open_mower_ros/services/${s%:*}_service.json"; done
  }
  # shellcheck disable=SC2032
  docker() { case $1 in exec) om && shift 2 && "$@" ;; *) echo "$labels" ;; esac; }
  id_of() { :; }
  l() { printf '{"a": "b", "mowbite.xcore.services": "%s", "z": "1"}' "$1"; }
  none='{"mowbite.xcore.firmware.major":"1"}'
  fits() {
    board=$2 labels=$3
    if os_services_fit "$(os_labels x)"; then r=yes; else r=no; fi
    [ $r = "$1" ] || bad "os: the board's services $2 with $3: $r"
  }
  fits yes "1 2 1" "$none"
  fits no "2 3 2" "$none"
  fits no "2 3 1" "$none"
  fits no "1 2 2" "$none"
  fits yes "2 3 2" "$(l 'DiffDriveService:1,2 MowerService:2,3 MetaService:1,2')"
  fits yes "1 2 1" "$(l 'DiffDriveService:1,2 MowerService:2,3 MetaService:1,2')"
  fits no "3 3 2" "$(l 'DiffDriveService:1,2 MowerService:2,3 MetaService:1,2')"
  fits no "1 2 1" "$(l 'DiffDriveService:12 MowerService:2')"
  fits no "1 2 1" "$(l 'DiffDriveService:1 NewService:1')"
  fits no "" "$none"
  rm -rf /opt/open_mower_ros
  exit "$fails"
) || fails=$?
stacks_root() { echo /stacks; }
find_parts() { :; }
os_labels() { :; }
os_services_fit() { [ ! -e /fake/no_fit ]; }
fw_blocked() { if [ -e /fake/fw_blocked ]; then return 0; fi; return 1; }
os_fw_major() { cat /fake/os_fw; }
free_mb() { cat /fake/free; }
check_room() { { echo "cache 0"; cat /fake/os_room 2> /dev/null; } > "$STATE/room"; }
in_registry() { [ -e /fake/reg_down ] && return 2; ! grep -qxF "$1" /fake/reg_gone 2> /dev/null; }
layers() { printf 'aaaaaaaaaaaa 241172480\n'; }
base_of() { [ "$1" = pl ] && echo r/om:edge; }
want_of() { echo "$C1 v1.0.0 release"; }
calib_run() { [ "$1" = read ] && cat /fake/datum 2> /dev/null; }
# (the release found at the last look as os_fresh says, its model nx60i fits)
os_index() { :; }
os_models_look() { mkdir -p "$OS_MODELS" && echo "nx60i nx60i svg" > "$OS_MODELS/fit" && status os_models nx60i; }
os_kept() { [ -e /fake/os_kept ]; }
os_info() { [ ! -e /fake/no_info ]; }
os_rpc() {
  case $1 in
  setup.get) cat /fake/os_setup 2> /dev/null ;;
  # (os_<method>.late: no answer the first time it's asked)
  alarm.get | system.hold)
    echo "rpc $1" >> /fake/calls
    if [ -e "/fake/os_$1.late" ]; then rm "/fake/os_$1.late"; else cat "/fake/os_$1" 2> /dev/null; fi
    ;;
  sound.list) cat /fake/os_sound 2> /dev/null ;;
  count.get) echo "rpc $1" >> /fake/calls && cat /fake/os_count 2> /dev/null ;;
  sound.speaker)
    echo "rpc $1 $2" >> /fake/calls
    echo '{"jsonrpc":"2.0","result":{"board_sounds":"pending"},"id":"x"}'
    echo '{"jsonrpc":"2.0","result":{"sounds":[],"board_sounds":"own"},"id":"x"}' > /fake/os_sound
    ;;
  *) false ;;
  esac
}
sleep() { :; }
# (docker here is partly a function)
timeout() {
  shift
  "$@"
}
up() { n=$(($(cat /fake/up) + 5)) && echo "$n" > /fake/up && echo "$n"; }
with_progress() {
  shift 2
  "$@"
}
pull_image() {
  echo "pull $1" >> /fake/calls
  [ ! -e /fake/drain ] || echo '{"current_state":"IDLE","is_charging":1,"emergency_reason":0,"battery_percentage":0.3}' > /fake/state
  [ ! -e /fake/fw_late ] || : > /fake/fw_blocked
  case $1 in
  *@*) echo "$1 sha256:om $1" >> /fake/refs && echo "sha256:om l1 l2 l3" >> /fake/layers ;;
  *) [ ! -e /fake/pull_fail ] && echo "$1 sha256:os -" >> /fake/refs && echo "sha256:os o1" >> /fake/layers ;;
  esac
}
mqtt() {
  case $1 in
  robot_state/json) [ -s /fake/state ] && cat /fake/state && return 0; return 27 ;;
  mowbite/hold) [ "${2:-}" = kept ] && cat /fake/os_hold 2> /dev/null; return 27 ;;
  *) for c in omq mowbite-mosquitto; do running "$c" && return 27; done; [ -e /fake/foreign ] && return 27; return 1 ;;
  esac
}
seen() {
  echo "seen $1 $2" >> /fake/calls
  [ ! -e /fake/om_nostart ] && [ ! -e "/fake/nostart_$1" ] && running "$(box "$1")"
}
start_part() { echo "start $1" >> /fake/calls; echo running > "/fake/c/$(box "$1")/status"; }
build_image() {
  echo "build $1" >> /fake/calls
  box_at pl sha256:pl r/pl:edge
  echo created > /fake/c/pl/status
}
build_done() { :; }
# (a stack's rm and up of a service on files)
compose() {
  local c="$2"
  shift 2
  echo "compose $c $*" >> /fake/calls
  case " $* " in
  *" rm "*) rm -rf "/fake/c/$c" ;;
  *" up "*)
    box_at "$c" "$(id_of "$(ref_of "$c")")" "$(ref_of "$c")"
    echo created > "/fake/c/$c/status"
    echo unless-stopped > "/fake/c/$c/policy"
    echo proj > "/fake/c/$c/project"
    printf 'bind|/vol/params|/data/params|true\nbind|/vol/ros|/data/ros|true\n' > "/fake/c/$c/mounts"
    ;;
  esac
}
os_compose() {
  local dir="$2" c
  shift 2
  echo "os_compose $dir $*" >> /fake/calls
  case " $* " in
  *" config --images "*) printf 'r/os:t1\neclipse-mosquitto:2.0.22\n' ;;
  *" config "*) [ -s "$dir/compose.yaml" ] && [ -s "$dir/.env" ] && sed -n 1p "$dir/compose.yaml" && cat /fake/os_targets ;;
  *" up "*)
    [ ! -e /fake/up_fail ] || return 1
    box_at mowbite-os sha256:os r/os:t1
    box_at mowbite-mosquitto sha256:mq2 eclipse-mosquitto:2.0.22
    for c in mowbite-os mowbite-mosquitto; do echo mbt-os > "/fake/c/$c/project"; echo "${c#mowbite-}" > "/fake/c/$c/service"; : > "/fake/c/$c/osl"; done
    echo os > /fake/c/mowbite-os/service
    ;;
  *" stop "*) [ -e /fake/os_stop_fail ] || for c in mowbite-os mowbite-mosquitto; do [ ! -d "/fake/c/$c" ] || echo exited > "/fake/c/$c/status"; done ;;
  esac
}
# docker for the OS's steps: filters by the files project, service and osl, restart policies, health, logs, the
# stack's files out of the image, the export. the rest as before (xargs runs the script)
# shellcheck disable=SC2032
docker() {
  local c a p='' s='' q='' o='' f='' img='' w=''
  [ "$1" != container ] || { w=$1; shift; }
  case $1 in
  ps)
    shift
    for a; do
      case $a in
      label=com.docker.compose.project=*) p=${a#*=} p=${p#*=} ;;
      label=com.docker.compose.service=*) s=${a#*=} s=${s#*=} ;;
      label=mowbite.os) o=1 ;;
      -q) q=1 ;;
      *'"mowbite.os"'*) f=1 ;;
      esac
    done
    for c in /fake/c/*; do
      c=${c##*/}
      [ -z "$p" ] || [ "$(cat "/fake/c/$c/project" 2> /dev/null)" = "$p" ] || continue
      [ -z "$s" ] || [ "$(cat "/fake/c/$c/service" 2> /dev/null)" = "$s" ] || continue
      [ -z "$o" ] || [ -e "/fake/c/$c/osl" ] || continue
      [ -z "$q$f" ] || running "$c" || continue
      if [ -n "$f" ]; then echo "$c|$(cat "/fake/c/$c/ref")|$([ -e "/fake/c/$c/osl" ] && echo os)"; else echo "$c"; fi
    done
    ;;
  inspect)
    case $3 in
    *RestartPolicy*) cat "/fake/c/$4/policy" ;;
    *Health.Status*) cat /fake/os_health 2> /dev/null || echo healthy ;;
    *Health.Log*) cat /fake/os_healthlog 2> /dev/null ;;
    *) command docker ${w:+"$w"} "$@" ;;
    esac
    ;;
  logs) cat /fake/os_log 2> /dev/null ;;
  rm)
    shift
    for c; do running "$c" && return 1; echo "rm $c" >> /fake/calls; rm -rf "/fake/c/$c"; done
    ;;
  update) [ -d "/fake/c/$3" ] && echo "${2#--restart=}" > "/fake/c/$3/policy" && echo "update $2 $3" >> /fake/calls ;;
  stop) echo "stop $2" >> /fake/calls; [ ! -e /fake/stop_fail ] && echo exited > "/fake/c/$2/status" ;;
  start) echo "start $2" >> /fake/calls; echo running > "/fake/c/$2/status" ;;
  exec)
    echo "exec $*" >> /fake/calls
    read -r a < /fake/export
    [ "$a" = 0 ] && cat /fake/os_map > /stacks/mowbite-os/export/map.json && cat /fake/os_report > /stacks/mowbite-os/export/report.json
    return "$a"
    ;;
  run)
    # (what the OS took over)
    case "$*" in *" /data.sh show 1 migrate.json "*) cat /fake/os_migrate 2> /dev/null && return; return 1 ;; esac
    for a; do
      [ "$a" = cat ] && img=1
      # (OpenMower's image looked into: one from before it knew mowable)
      if [ "$a" = grep ]; then
        case "$*" in *' sha256:om -q mowable '*) [ ! -e /fake/om_old ] ;; *) return 2 ;; esac
        return
      fi
    done
    if [ -n "$img" ]; then
      for a; do :; done
      cat "/fake/osimg/${a##*/}" 2> /dev/null
    else
      command docker ${w:+"$w"} "$@"
    fi
    ;;
  *) command docker ${w:+"$w"} "$@" ;;
  esac
}
# the note of the OS's import: taken $1, why something wasn't $2, its state $3
took() {
  printf '{\n "state": "%s",\n "taken": [%s],\n "not_taken": [{"key": "ll/x", "why": "%s"}],\n "imported": {}\n}\n' "${3:-done}" "${1-"\"map\", \"datum\""}" "${2:-unknown}" > /fake/os_migrate
}
# the report of an export with what's lost $1, from OpenMower's datum
report() { printf '{"lost": [%s], "datum": {"datum_lat": %s, "datum_long": 9.2, "datum_height": 0.0}}\n' "$1" "${2:-53.1}" > /fake/os_report; }
# an export that works, with the map $1 and nothing lost
exports() {
  echo 0 > /fake/export
  echo "${1:-$os_map}" > /fake/os_map
  report ''
}
os_map='{"areas":[{"id":"os","type":"mow"}]}'
# the world as it was on the OS once more (on_os, on_os_stacks)
os_again() {
  cp -p /fake/on_os /st/status
  rm -rf /stacks && cp -rp /fake/on_os_stacks /stacks
  for c in om omq pl mb; do echo no > "/fake/c/$c/policy"; echo exited > "/fake/c/$c/status"; done
  for c in mowbite-os mowbite-mosquitto; do echo running > "/fake/c/$c/status"; done
}
policies() { for c in om omq pl mb; do printf '%s:%s:%s ' "$c" "$(cat "/fake/c/$c/policy" 2> /dev/null)" "$(cat "/fake/c/$c/status" 2> /dev/null)"; done; }
on_om() { [ "$(policies)" = "om:unless-stopped:running omq:unless-stopped:running pl:unless-stopped:running mb:unless-stopped:running " ]; }
# on the OS as before, the way back offered
on_still() { running mowbite-os && [ -z "$(get switch_os)" ] && [ "$(get os_switch | cut -d' ' -f1)" = on ]; }
no_notes() { ! grep -qE '^(switch_os|os_ran|os_drop|os_image|os_env|os_data|os_safety|gone_[a-z_]*) ' /st/status; }
last() { grep -n -- "$1" /fake/calls | tail -n1 | cut -d: -f1; }

# offered: the image here, from its registry next to OpenMower, with OpenMower deleted first, and not
os_fresh
status os_release
os_look
[ -z "$(get os_switch)" ] || bad "os: offered without its release: $(get os_switch)"
os_fresh
rm "$CONF"
os_look
[ "$(get os_switch)" = "no model" ] || bad "os: offered without its model picked: $(get os_switch)"
os_fresh
echo "os_model sa650" > "$CONF"
os_look
[ "$(get os_switch)" = "no model" ] || bad "os: offered for a model that doesn't fit: $(get os_switch)"
os_fresh
os_look
[ "$(get os_switch)" = "yes 0 keep import" ] || bad "os: not offered with its image here: $(get os_switch)"
: > /fake/os_kept
os_look
[ "$(get os_switch)" = "yes 0 keep kept" ] || bad "os: data_dir with the OS's data not said: $(get os_switch)"
os_fresh
os_away
echo 3000 > /fake/free
os_look
[ "$(get os_switch)" = "yes 230 keep import" ] || bad "os: not offered from its registry: $(get os_switch)"
echo 1000 > /fake/free
echo "img 0123456789ab 1258291200 - dangling" > /fake/os_room
check_room
os_look
[ "$(get os_switch)" = "yes 230 keep import" ] || bad "os: what nothing needs not counted: $(get os_switch)"
rm /fake/os_room
check_room
os_look
[ "$(get os_switch)" = "no room 2174 1000" ] || bad "os: room with OpenMower's image counted that isn't: $(get os_switch)"
# (OpenMower's and the OS's images as big as on a mower)
big_sizes() { printf 'sha256:om 5.8GB\nsha256:os 1.3GB\n' > /fake/sizes; }
# (an image without a tag has its size too)
(
  echo 'sha256:nt l9' >> /fake/layers
  echo 'r/nt@sha256:d9 sha256:nt sha256:d9' >> /fake/refs
  echo 'sha256:nt 600MB' > /fake/sizes
  [ "$(image_bytes sha256:nt)" = 600000000 ] || bad "an image without a tag: $(image_bytes sha256:nt) bytes"
  sed -i '/sha256:nt/d' /fake/layers /fake/refs
  rm -f /fake/sizes
  exit "$fails"
) || fails=$?
big_sizes
os_look
[ "$(get os_switch)" = "yes 230 drop import" ] || bad "os: not offered with OpenMower deleted first: $(get os_switch)"
echo r/om@sha256:dom > /fake/reg_gone
os_look
[ "$(get os_switch)" = "no prev" ] || bad "os: OpenMower deleted though its registry hasn't it: $(get os_switch)"
for w in datum data registry image import writable files openmower pending sound stack firmware; do
  os_fresh
  case $w in
  datum) echo 'll/services/gps/datum_long 9.2' > /fake/datum ;;
  data) printf 'volume|params|/data/params|true\nbind|/vol/ros|/data/ros|true\n' > /fake/c/om/mounts ;;
  registry) os_away && : > /fake/reg_down ;;
  image) os_away && echo r/os:t1 > /fake/reg_gone ;;
  import) sed -i '/export/d' /fake/os_targets ;;
  writable) sed -i '3d' /fake/os_targets ;;
  files) rm /fake/osimg/mosquitto.conf ;;
  openmower) echo exited > /fake/c/om/status ;;
  pending) status pending_mowbite x ;;
  sound) status sound_pending 1000 volume 30 ;;
  stack) mkdir /stacks/mowbite-os ;;
  firmware) : > /fake/no_fit ;;
  esac
  os_look
  case $w in writable) w=import ;; sound) w=pending ;; esac
  [ "$(get os_switch)" = "no $w" ] || bad "os: $w not said: $(get os_switch)"
  echo 'listener 1883' > /fake/osimg/mosquitto.conf
done
# the stack's .env made anew from the image's env.example, what was changed in it by hand kept, the updater's own not
os_fresh
mkdir -p /stacks/mowbite-os
printf 'MOWBITE_OS_TAG=\nTZ=Europe/Berlin\nMOWBITE_DATA_DIR=/d/old\nMOWBITE_JOURNAL_DIR=/d/journal\n' > /stacks/mowbite-os/env.example
printf 'MOWBITE_OS_TAG=t0\r\nTZ=Europe/Paris\r\nMOWBITE_DATA_DIR=/d/mine\r\nMOWBITE_JOURNAL_DIR=/d/journal\r\nEXTRA=1\r\nMOWBITE_IMPORT_ROS=/x\r\nMOWBITE_OS_CHANNEL=stable\r\n' > /stacks/mowbite-os/.env
sed -i 's|^MOWBITE_JOURNAL_DIR=.*|MOWBITE_JOURNAL_DIR=/d/j2|' /fake/osimg/env.example
status os_stack mbt-os
os_files r/os:t1@sha256:d0 /tmp/os.env "53.1 9.2 0 /vol/ros /vol/params nx60i openmower-v2"
[ "$(sort /tmp/os.env/.env | tr '\n' ' ')" = "EXTRA=1 MOWBITE_DATA_DIR=/d/mine MOWBITE_DATUM_HEIGHT=0 MOWBITE_DATUM_LAT=53.1 MOWBITE_DATUM_LONG=9.2 MOWBITE_IMPORT_PARAMS=/vol/params MOWBITE_IMPORT_ROS=/vol/ros MOWBITE_JOURNAL_DIR=/d/j2 MOWBITE_MODEL=openmower-v2 MOWBITE_OS_CHANNEL=preview MOWBITE_OS_TAG=t1@sha256:d0 MOWBITE_PLATFORM=nx60i TZ=Europe/Paris " ] ||
  bad "os: the .env from before not kept as it should: $(sort /tmp/os.env/.env | tr '\n' ' ')"
# the owner's count 0 in it with the time, once and not the one from before. without it none, also not from before
cp "$CONF" /tmp/conf.was
echo 'MOWBITE_COUNT_OFF=5' >> /stacks/mowbite-os/.env
for w in 0 1 ''; do
  { cat /tmp/conf.was && [ -z "$w" ] || echo "count $w"; } > "$CONF"
  t=$(cat /fake/now)
  os_files r/os:t1@sha256:d0 /tmp/os.env "53.1 9.2 0 /vol/ros /vol/params nx60i openmower-v2"
  v=$(grep '^MOWBITE_COUNT_OFF=' /tmp/os.env/.env)
  if [ "$w" = 0 ]; then
    [ "${v#*=}" -gt "$t" ] && [ "${v#*=}" -le "$(cat /fake/now)" ] || bad "os: count 0 not passed on with its time: $v ($t)"
  else
    [ -z "$v" ] || bad "os: passed on as not counted with count '$w': $v"
  fi
done
cp /tmp/conf.was "$CONF"
(
  os_kept() { [ "$1" = /d/mine ]; }
  os_look
)
[ "$(get os_switch)" = "yes 0 keep kept" ] || bad "os: the data_dir set by hand not looked at: $(get os_switch)"
rm -rf /tmp/os.env /stacks/mowbite-os
status os_stack
sed -i 's|^MOWBITE_JOURNAL_DIR=.*|MOWBITE_JOURNAL_DIR=/d/journal|' /fake/osimg/env.example
# the CGI only what's offered
cp /r/www/cgi-bin/updater /fake/cgi
cgi() { REQUEST_METHOD=POST CONTENT_TYPE=application/json QUERY_STRING=$1 sh /fake/cgi > /dev/null 2>&1; }
os_fresh
rm -f "$REQ"
cgi switch=os
cgi switch=openmower
[ ! -s "$REQ" ] || bad "os: asked for without an offer: $(cat "$REQ")"
status os_switch yes 0 keep import
cgi switch=os
cgi switch=openmower
[ "$(cat "$REQ")" = "switch os" ] || bad "os: the way there not asked for: $(cat "$REQ")"
rm -f "$REQ"
status os_switch on 1
cgi switch=os
cgi switch=openmower
[ "$(cat "$REQ")" = "switch openmower" ] || bad "os: the way back not asked for: $(cat "$REQ")"
rm -f "$REQ"
# the OS's release kept to, none or the newest again
posted() { printf '%s' "$1" | CONTENT_LENGTH=${#1} cgi conf; }
posted 'os os-0123456789ab' && [ "$(conf os "")" = os-0123456789ab ] && posted 'at 04:00' && [ "$(conf os "")" = os-0123456789ab ] &&
  posted 'os t2' && [ "$(conf os "")" = os-0123456789ab ] && posted 'os none' && [ "$(conf os "")" = none ] &&
  [ "$(conf at "")" = 04:00 ] || bad "cgi: conf os not set and cleared: $(tr '\n' ' ' < "$CONF")"
# the model only one that fits, none takes it away
status os_models nx60i,openmower-v2
posted 'os_model openmower-v2' && [ "$(conf os_model "")" = openmower-v2 ] && posted 'os_model sa650' &&
  [ "$(conf os_model "")" = openmower-v2 ] && posted 'os_model none' && [ -z "$(conf os_model "")" ] ||
  bad "cgi: conf os_model not as it fits: $(tr '\n' ' ' < "$CONF")"
echo "os_model nx60i" > "$CONF"
# the release from the signed index: the stable one with the highest serial or the one kept to, an os's with its image in
# OS_REPO by its digest and its platforms, nothing without a good signature. the models of it that fit this mower, a
# picture each, for the page
(
  eval "$(sed -n '/^os_index() {/,/^}/p; /^os_channel() {/,/^}/p; /^os_models_look() {/,/^}/p' /r/updater.sh)"
  # (cut: a download that breaks off, wget says so)
  wget() {
    for u; do :; done
    u=/fake/rel/${u#*/releases/download/}
    [ ! -e /fake/rel/cut ] || { head -c 40 "$u" 2> /dev/null; return 1; }
    cat "$u" 2> /dev/null
  }
  ssh-keygen -q -t ed25519 -N '' -f /tmp/k > /dev/null
  printf 'mowbite namespaces="mowbite-index" %s\n' "$(cut -d' ' -f1,2 /tmp/k.pub)" > /tmp/signers
  OS_SIGNERS=/tmp/signers
  mkdir -p /fake/rel/index /fake/rel/os-222222222222
  D=$(echo d | sha256sum | cut -c1-64)
  e() { printf '  {"component": "%s", "channel": "%s", "serial": %s, "release": "%s", "platforms": [%s], "image": "%s"},\n' "$@"; }
  {
    echo '{'
    echo ' "schema": 1,'
    echo ' "bundles": ['
    e os stable 5 os-111111111111 '"nx60i"' "r/os:a-arm64@sha256:$D"
    e os stable 7 os-222222222222 '"nx60i", "yardforce_nx60i"' "r/os:b-arm64@sha256:$D"
    e os preview 9 os-333333333333 '"nx60i"' "r/os:c-arm64@sha256:$D"
    e os stable 8 os-444444444444 '"nx60i"' "x/os:d-arm64@sha256:$D"
    e os stable 8 os-555555555555 '"nx60i"' 'r/os:e-arm64'
    e app stable 10 app-666666666666 '"nx60i"' "r/os:f-arm64@sha256:$D"
    echo '  {"component": "os", "channel": "stable", "serial": 9, "release": "os-777777777777", "image": "r/os:g@sha256:'"$D"'"}'
    echo ' ]'
    echo '}'
  } > /fake/rel/index/index.json
  ssh-keygen -Y sign -q -f /tmp/k -n mowbite-index /fake/rel/index/index.json
  : > "$CONF"
  os_index
  [ "$(get os_release)" = "os-222222222222 r/os:b-arm64@sha256:$D nx60i,yardforce_nx60i" ] || bad "os: not the newest stable release: $(get os_release)"
  [ "$(os_channel)" = stable ] || bad "os: the channel of a stable release: $(os_channel)"
  echo "os os-333333333333" > "$CONF"
  os_index
  [ "$(get os_release | cut -d' ' -f1)" = os-333333333333 ] || bad "os: not the release kept to: $(get os_release)"
  [ "$(os_channel)" = preview ] || bad "os: the channel of the release kept to: $(os_channel)"
  echo "os t1" > "$CONF"
  os_index
  [ "$(get os_release | cut -d' ' -f1)" = os-222222222222 ] || bad "os: a tag from before not taken as the newest: $(get os_release)"
  echo "os none" > "$CONF"
  os_index
  [ -z "$(get os_release)" ] || bad "os: a release with os none: $(get os_release)"
  [ "$(os_channel)" = unknown ] || bad "os: a channel without a release: $(os_channel)"
  : > "$CONF"
  sed -i 's/"serial": 5,/"serial": 50,/' /fake/rel/index/index.json
  os_index
  [ -z "$(get os_release)" ] || bad "os: a release from an index changed after its signature: $(get os_release)"
  ssh-keygen -q -t ed25519 -N '' -f /tmp/k2 > /dev/null
  rm /fake/rel/index/index.json.sig
  ssh-keygen -Y sign -q -f /tmp/k2 -n mowbite-index /fake/rel/index/index.json
  os_index
  [ -z "$(get os_release)" ] || bad "os: a release from an index signed by another key: $(get os_release)"

  status os_release "os-222222222222 r/os:b-arm64@sha256:$D nx60i,yardforce_nx60i"
  om_env() { echo /tmp/om.env; }
  printf 'export HARDWARE_PLATFORM="2"\r\nESC_TYPE=xesc_mini # the one it has\nMOWER=YardForceSA650\n' > /tmp/om.env
  calib_run() { [ "$1" = read ] && printf 'll/board "YardForce"\nbackup x\n'; }
  r=/fake/rel/os-222222222222
  cat > $r/models.txt << 'TXT'
# models
nx60i platform=nx60i confirm=owner HARDWARE_PLATFORM=2 ESC_TYPE=xesc_2040,xesc_mini ll/board=YardForce
openmower-v2 platform=nx60i confirm=owner HARDWARE_PLATFORM=2
sa650 platform=nx60i confirm=owner MOWER=YardForceSA500
alone platform=nx60i HARDWARE_PLATFORM=2
tron platform=tron confirm=owner HARDWARE_PLATFORM=2
low platform=nx60i confirm=owner hardware=2
nothing platform=nx60i confirm=owner HARDWARE_PLATFORM=2
badsum platform=nx60i confirm=owner HARDWARE_PLATFORM=2
yf_nx60i platform=yardforce_nx60i confirm=owner HARDWARE_PLATFORM=2
nx60i platform=nx60i confirm=owner
TXT
  printf '<svg/>' > $r/nx60i.svg
  printf 'png' > $r/openmower-v2.png
  printf 'x' > $r/badsum.svg
  for k in sa650 alone tron low yf_nx60i; do cp $r/nx60i.svg $r/$k.svg; done
  j() { printf '"%s": {"texts": {"en": {"name": "%s", "text": "x", "board": "x"}}, "image": {"type": "%s", "sha256": "%s", "bytes": %s}}' "$1" "$1" "$2" "$(sha256sum < "$r/$3" | cut -c1-64)" "$(wc -c < "$r/$3")"; }
  {
    echo '{'
    echo "$(j nx60i image/svg+xml nx60i.svg),"
    echo "$(j openmower-v2 image/png openmower-v2.png),"
    for k in sa650 alone tron low yf_nx60i; do echo "$(j $k image/svg+xml $k.svg),"; done
    j badsum image/svg+xml nx60i.svg && echo
    echo '}'
  } > $r/models.json
  os_models_look
  [ "$(get os_models)" = nx60i,openmower-v2,yf_nx60i ] && [ "$(os_fit openmower-v2)" = nx60i ] && [ "$(os_fit yf_nx60i)" = yardforce_nx60i ] && ! os_fit sa650 > /dev/null ||
    bad "os: not the models that fit: $(get os_models), $(tr '\n' ' ' < "$OS_MODELS/fit")"
  # (a download cut short isn't the file: not taken and not kept for its release)
  rm -rf "$OS_MODELS"
  : > /fake/rel/cut
  os_models_look
  [ "$(get os_models)" = - ] && [ ! -e "$OS_MODELS/release" ] || bad "os: models from a download cut short: $(get os_models)"
  rm /fake/rel/cut
  os_models_look
  [ "$(get os_models)" = nx60i,openmower-v2,yf_nx60i ] || bad "os: no models after a download cut short: $(get os_models)"
  # the two files as the signed index names them (models_txt_sha256, models_json_sha256, its lines written without
  # spaces too): another one isn't used and nothing fits, also one kept from before. an index without them as before
  idx() {
    printf '{"bundles":[\n{"component":"os","channel":"stable","serial":7,"release":"os-222222222222","platforms":["nx60i","yardforce_nx60i"],"image":"r/os:b-arm64@sha256:%s"%s}\n]}\n' "$D" "$1" > /fake/rel/index/index.json
    rm -f /fake/rel/index/index.json.sig
    ssh-keygen -Y sign -q -f /tmp/k -n mowbite-index /fake/rel/index/index.json
    os_index
    os_models_look
  }
  ts=$(sha256sum < $r/models.txt | cut -c1-64)
  js=$(sha256sum < $r/models.json | cut -c1-64)
  idx ",\"models_txt_sha256\":\"$ts\",\"models_json_sha256\":\"$js\""
  [ "$(get os_release | cut -d' ' -f1)" = os-222222222222 ] && [ "$(get os_models)" = nx60i,openmower-v2,yf_nx60i ] ||
    bad "os: its models with the sums its index names: $(get os_release), $(get os_models)"
  for x in ",\"models_txt_sha256\":\"$ts\",\"models_json_sha256\":\"$ts\"" ",\"models_txt_sha256\":\"$js\"" ",\"models_json_sha256\":\"abc\""; do
    idx "$x"
    [ "$(get os_models)" = - ] && ! os_fit nx60i > /dev/null && [ ! -e "$OS_MODELS/models.txt" ] || bad "os: models that aren't the ones its index names ($x): $(get os_models)"
  done
  idx ""
  [ "$(get os_models)" = nx60i,openmower-v2,yf_nx60i ] || bad "os: no models with an index that names no sums: $(get os_models)"
  # (the page: their entries as they are, a picture by its type and nothing it runs)
  out=$(REQUEST_METHOD=GET QUERY_STRING=models sh /fake/cgi 2> /dev/null | tr -d '\r')
  [ "$out" = "$(printf 'Content-Type: application/json\nCache-Control: no-store\n\n{"release":"os-222222222222","models":{%s,%s,%s}}' "$(j nx60i image/svg+xml nx60i.svg)" "$(j openmower-v2 image/png openmower-v2.png)" "$(j yf_nx60i image/svg+xml yf_nx60i.svg)")" ] ||
    bad "cgi: models not as they fit: $out"
  out=$(REQUEST_METHOD=GET QUERY_STRING=models=nx60i sh /fake/cgi 2> /dev/null | tr -d '\r')
  printf '%s' "$out" | grep -qx 'Content-Type: image/svg+xml' && printf '%s' "$out" | grep -q "^Content-Security-Policy: default-src 'none'.*sandbox" &&
    [ "$(printf '%s' "$out" | tail -n1)" = '<svg/>' ] || bad "cgi: a model's picture: $out"
  out=$(REQUEST_METHOD=GET QUERY_STRING=models=sa650 sh /fake/cgi 2> /dev/null | tr -d '\r' | tail -n1)
  [ "$out" = bad ] || bad "cgi: the picture of a model that doesn't fit: $out"
  # (too big: models.txt, a picture)
  rm -rf "$OS_MODELS"
  OS_MAX_TXT=100
  os_models_look
  OS_MAX_TXT=16384
  [ "$(get os_models)" = - ] || bad "os: models from a models.txt too big: $(get os_models)"
  rm -rf "$OS_MODELS"
  OS_MAX_PIC=5
  os_models_look
  [ "$(get os_models)" = openmower-v2 ] || bad "os: a picture too big taken: $(get os_models)"
  status os_release
  os_models_look
  [ -z "$(get os_models)" ] && [ ! -e "$OS_MODELS" ] || bad "os: models without a release: $(get os_models)"
  exit "$fails"
) || fails=$?
rm -rf /fake/rel /tmp/k* /tmp/signers /tmp/om.env
# only from the home network: asked under another name (dns rebinding) nothing
asked() { rm -f "$REQ" && HTTP_HOST=$1 MOWBITE_ORIGINS=${2:-} cgi check && [ -s "$REQ" ]; }
for h in evil.example.com evil.example.com:8083 8.8.8.8 '[2001:db8::1]:8083' 'a b' 192.168.1.5.example.com openmower.; do
  ! asked "$h" || bad "cgi: asked under $h"
done
for h in '' localhost:8083 host.docker.internal:8083 192.168.1.5:8083 172.20.0.1 10.0.0.2 100.100.1.2 '[::1]:8083' '[fd00::1]:8083' openmower:8083 mower.fritz.box; do
  asked "$h" || bad "cgi: $h turned away"
done
asked mower.example.org:8083 'http://x.lan, https://mower.example.org' || bad "cgi: a host of MOWBITE_ORIGINS turned away"
! asked mower.example.org 'https://other.example.org' || bad "cgi: a host not in MOWBITE_ORIGINS asked"
rm -f "$REQ"

# the way there: kept, pulled, stopped (the brokers last), the stack made, seen
os_fresh
os_away
alone os os_switch os
[ "$(get os | cut -d' ' -f1,3)" = "switched import" ] && [ "$(get os_switch | cut -d' ' -f1)" = on ] || bad "os: not switched: $(get os), $(get os_switch)"
[ "$(policies)" = "om:no:exited omq:no:exited pl:no:exited mb:no:exited " ] || bad "os: OpenMower's world not stopped: $(policies)"
[ "$(get os_ran)" = "om:unless-stopped:running omq:unless-stopped:running pl:unless-stopped:running mb:unless-stopped:running" ] || bad "os: not noted: $(get os_ran)"
running mowbite-os && running mowbite-mosquitto && [ "$(get os_stack)" = mbt-os ] || bad "os: its stack not started"
called 'os_compose.* up .*--force-recreate' || bad "os: its containers not made anew, an old halt would count"
[ "$(first '^pull r/os:t1')" -lt "$(first '^stop')" ] && [ "$(last '^stop om$')" -lt "$(first '^stop omq')" ] && [ "$(first '^stop omq')" -lt "$(first 'os_compose.* up ')" ] ||
  bad "os: not in its order: $(grep '^pull\|^stop\|up -d' /fake/calls | tr '\n' '|')"
grep -qx 'MOWBITE_OS_TAG=t1' /stacks/mowbite-os/.env && grep -qx 'MOWBITE_PLATFORM=nx60i' /stacks/mowbite-os/.env && grep -qx 'MOWBITE_MODEL=nx60i' /stacks/mowbite-os/.env &&
  grep -qx 'MOWBITE_OS_CHANNEL=preview' /stacks/mowbite-os/.env &&
  grep -qx 'MOWBITE_DATUM_LAT=53.1' /stacks/mowbite-os/.env && grep -qx 'MOWBITE_DATUM_LONG=9.2' /stacks/mowbite-os/.env &&
  grep -qx 'MOWBITE_DATUM_HEIGHT=0' /stacks/mowbite-os/.env && grep -qx 'MOWBITE_IMPORT_ROS=/vol/ros' /stacks/mowbite-os/.env && grep -qx 'MOWBITE_IMPORT_PARAMS=/vol/params' /stacks/mowbite-os/.env &&
  grep -qx 'MOWBITE_DATA_DIR=/d/os' /stacks/mowbite-os/.env && [ -s /stacks/mowbite-os/compose.yaml ] && [ -d /stacks/mowbite-os/export ] ||
  bad "os: its stack's files: $(tr '\n' ' ' < /stacks/mowbite-os/.env)"
[ -n "$(data_dirs openmower update)" ] && [ "$(get os_data)" = "$(data_dirs openmower update | head -n1)" ] || bad "os: OpenMower's data not kept"
[ "$(grep -c '^hold' /fake/calls)" = 1 ] && [ "$(first '^hold')" -lt "$(first '^stop')" ] || bad "os: held other than once before the stop"
# what it took over: the map and the settings it knows, no ntrip access is no fault, else said what's missing
for w in "" ntrip nomap mapless part broken unknown unread; do
  case $w in
  "") took ;;
  ntrip) took '"map", "datum"' 'invalid: host or mountpoint missing' ;;
  nomap) took '"geometry.robot_width"' 'invalid: area 3 has 2 points' ;;
  mapless) took '' missing ;;
  part) took '"map", "datum"' invalid ;;
  broken) took '"map"' unknown failed ;;
  unknown) echo '{}' > /fake/os_migrate ;;
  unread) rm /fake/os_migrate ;;
  esac
  case $w in ntrip) want= ;; mapless) want=nomap ;; broken) want=part ;; unread) want=unknown ;; *) want=$w ;; esac
  [ "$(os_took)" = "$want" ] || bad "os: what it took over ($w): $(os_took)"
done
(
  took '' invalid
  status switch_os os wait
  os_wait
  [ "$(get os | cut -d' ' -f1,3-)" = "switched import nomap" ] || bad "os: a map not taken over not said: $(get os)"
  status os_image "$(get os_image | cut -d' ' -f1-3) kept"
  status switch_os os wait
  os_wait
  [ "$(get os | cut -d' ' -f1,3-)" = "switched kept" ] || bad "os: its own data from before, but: $(get os)"
  exit "$fails"
) || fails=$?
status os switched "$(now)" import
status os_image "$(get os_image | cut -d' ' -f1-3) import"
took
# meanwhile OpenMower and what stopped with it are left alone
: > /fake/calls
run request openmower mowbite planner
[ "$(get openmower)" = "error os" ] && [ "$(get mowbite)" = "error os" ] && [ "$(get planner)" = "error os" ] && ! called '^start\|^restart\|^pull\|^compose' ||
  bad "os: a part updated next to the OS: $(get openmower), $(get mowbite), $(get planner)"
[ -z "$(gone_due)" ] || bad "os: a build due next to the OS"
(
  os_ref() { return 1; }
  os_look
)
[ "$(get os_switch | cut -d' ' -f1)" = on ] || bad "os: its setting gone on the OS took the way back: $(get os_switch)"
# a safety check of its setup failed: said for the way back's warning, as long as it stands
echo '{"jsonrpc":"2.0","result":{"step":null,"safety":{"open":false,"why":"CHECK_FAILED"}},"id":"x"}' > /fake/os_setup
os_look
[ "$(get os_safety)" = check_failed ] || bad "os: a failed check of its setup not said: $(get os_safety)"
# (kept while the OS doesn't answer or says an error)
mv /fake/os_setup /fake/os_setup.x
os_look
[ "$(get os_safety)" = check_failed ] || bad "os: a failed check forgotten without an answer: $(get os_safety)"
echo '{"jsonrpc":"2.0","error":{"code":-32603,"message":"x"},"id":"x"}' > /fake/os_setup
os_look
[ "$(get os_safety)" = check_failed ] || bad "os: a failed check forgotten with an error for an answer: $(get os_safety)"
rm /fake/os_setup.x
echo '{"jsonrpc":"2.0","result":{"step":null,"safety":{"open":true,"why":null}},"id":"x"}' > /fake/os_setup
os_look
[ -z "$(get os_safety)" ] || bad "os: a failed check said after it passed: $(get os_safety)"
echo '{"jsonrpc":"2.0","result":{"safety":{"open":false,"why":"CHECK_FAILED"}},"id":"x"}' > /fake/os_setup
os_look
# back: the OS's map into OpenMower's map.json with its owner and rights, OpenMower's world as it was
cp -p /st/status /fake/on_os
cp -rp /stacks /fake/on_os_stacks
chown 1000:1001 /vol/ros/map.json
chmod 640 /vol/ros/map.json
exports
echo '{"jsonrpc":"2.0","result":{"sounds":[],"board_sounds":"quiet"},"id":"x"}' > /fake/os_sound
: > /fake/calls
alone os os_switch openmower
[ "$(get os | cut -d' ' -f1,3-)" = "back map" ] && on_om && no_notes || bad "os: not back: $(get os), $(policies)"
[ "$(first '^rpc sound.speaker {"present":false}$')" -lt "$(first '^exec')" ] && [ -z "$(get os_sounds)" ] ||
  bad "os: the board's own sounds not back before its export: $(grep '^rpc\|^exec' /fake/calls | tr '\n' '|'), $(get os_sounds)"
rm -f /fake/os_sound
[ "$(cat /vol/ros/map.json)" = "$os_map" ] && [ "$(stat -c %u:%g:%a /vol/ros/map.json)" = 1000:1001:640 ] || bad "os: the map not taken: $(cat /vol/ros/map.json), $(stat -c %u:%g:%a /vol/ros/map.json)"
! running mowbite-os && ! running mowbite-mosquitto && [ "$(get os_stack)" = mbt-os ] || bad "os: the OS not stopped"
[ "$(first '^start omq')" -lt "$(first '^start om$')" ] && [ "$(first '^hold')" -lt "$(first '^start om$')" ] || bad "os: OpenMower before its broker or unheld"
[ "$(data_dirs openmower | wc -l)" -ge 2 ] || bad "os: what OpenMower had not kept before the map came"
# lost, busy, an export that fails, one not safe for OpenMower (an inactive area in its map, an area's mowable or active
# lost, no report) and one that is (the inactive area left out). without an area while OpenMower has some (or its map
# can't be read), from another datum or none, an area not to be mowed for an OpenMower that doesn't know that: its own
# kept. taken: none on both sides, OpenMower without a map, the datum the same to 2 cm, the area for a newer OpenMower
for w in lost busy failed gone out inactive mowable active noreport left empty nav nodock unread bare nomap moved nodatum nowhere close dont dont_new; do
  os_again
  echo '{"areas":["front"]}' > /vol/ros/map.json
  rm -f /fake/om_old
  echo "$os_map" > /fake/os_map
  report '{"kind": "drawn"}'
  case $w in
  lost) echo 0 > /fake/export ;;
  busy) echo 2 > /fake/export ;;
  failed) echo 1 > /fake/export ;;
  gone) echo exited > /fake/c/mowbite-os/status && echo "0 unknown" > /fake/mower ;;
  out) echo "0 MOWING" > /fake/mower ;;
  inactive | left)
    echo 0 > /fake/export
    report '{"kind": "inactive", "id": "Wg1", "name": "Weg"}'
    if [ $w = inactive ]; then echo '{"areas": [{"id": "Wg1", "properties": {"type": "mow"}}, {"id": "G2", "properties": {"type": "mow"}}]}' > /fake/os_map; else echo '{"areas": [{"id": "G2", "properties": {"type": "mow"}}]}' > /fake/os_map; fi
    ;;
  mowable | active)
    echo 0 > /fake/export
    report "{\"kind\": \"property\", \"id\": \"N3\", \"name\": \"\", \"key\": \"$w\"}"
    ;;
  noreport) echo 0 > /fake/export && : > /fake/os_report ;;
  empty | nav | nodock | unread | bare | nomap)
    echo 0 > /fake/export
    echo '{"areas": [ ], "docking_stations": []}' > /fake/os_map
    echo '{"lost": [], "datum": null}' > /fake/os_report
    case $w in
    nav) echo '{"areas": [{"id": "N1", "properties": {"type": "nav"}}]}' > /fake/os_map && report '' ;;
    nodock) echo '{"areas": [ ], "docking_stations": [{"id": "D"}]}' > /fake/os_map && report '' ;;
    unread) : > /fake/fail_show ;;
    bare) echo '{ "areas": [] }' > /vol/ros/map.json ;;
    nomap) rm /vol/ros/map.json ;;
    esac
    ;;
  moved | close)
    echo 0 > /fake/export
    if [ $w = moved ]; then report '' 53.1000004; else report '' 53.10000009; fi
    ;;
  nodatum) echo 0 > /fake/export && echo '{"lost": [{"kind": "data", "key": "datum"}], "datum": null}' > /fake/os_report ;;
  nowhere) echo 0 > /fake/export && report '' && mv /fake/datum /fake/datum.x ;;
  dont | dont_new)
    echo 0 > /fake/export
    report ''
    echo '{"areas": [{"id": "G2", "properties": {"mowable": false, "type": "mow"}}]}' > /fake/os_map
    [ $w = dont_new ] || : > /fake/om_old
    ;;
  esac
  own=$(cat /vol/ros/map.json 2> /dev/null)
  alone os os_switch openmower
  echo 1 > /fake/mower
  rm -f /fake/fail_show
  [ ! -e /fake/datum.x ] || mv /fake/datum.x /fake/datum
  case $w in
  empty | nav | nodock | unread | moved | nodatum | nowhere | dont)
    case $w in empty | nav | nodock | unread) why=empty ;; dont) why=unsafe ;; *) why=datum ;; esac
    [ "$(get os | cut -d' ' -f1,3-)" = "back old $why" ] && on_om && no_notes && [ "$(cat /vol/ros/map.json)" = "$own" ] ||
      bad "os: OpenMower's map not kept ($w): $(get os), $(cat /vol/ros/map.json)"
    ;;
  bare | nomap | close | dont_new)
    [ "$(get os | cut -d' ' -f1,3-)" = "back map" ] && on_om && cmp -s /fake/os_map /vol/ros/map.json || bad "os: the OS's map not taken ($w): $(get os), $(cat /vol/ros/map.json)"
    ;;
  lost) [ "$(get os | cut -d' ' -f1,3-)" = "back map lost" ] && on_om || bad "os: lost not said: $(get os)" ;;
  out) [ "$(get os)" = "error not_docked" ] && running mowbite-os && [ -z "$(get switch_os)" ] || bad "os: back while it drives: $(get os)" ;;
  busy) [ "$(get os)" = "error busy" ] && running mowbite-os && [ -n "$(get os_ran)" ] && [ -z "$(get switch_os)" ] || bad "os: busy, but: $(get os)" ;;
  inactive | mowable | active | noreport)
    [ "$(get os | cut -d' ' -f1,3-)" = "back old unsafe" ] && on_om && [ "$(cat /vol/ros/map.json)" = '{"areas":["front"]}' ] ||
      bad "os: an export not safe ($w) taken: $(get os), $(cat /vol/ros/map.json)"
    ;;
  left) [ "$(get os | cut -d' ' -f1,3-)" = "back map lost" ] && on_om && grep -q G2 /vol/ros/map.json || bad "os: an inactive area left out not taken: $(get os)" ;;
  *)
    [ "$(get os | cut -d' ' -f1,3-)" = "back old" ] && on_om && [ "$(cat /vol/ros/map.json)" = '{"areas":["front"]}' ] ||
      bad "os: export $w, but: $(get os), $(cat /vol/ros/map.json)"
    ;;
  esac
done
# on after a stop halfway at its export, nothing asked the dock yet: an export that fails doesn't say the mower is idle,
# the OS stays while it's out. in the dock back with OpenMower's map from before
for w in out docked; do
  os_again
  echo '{"areas":["front"]}' > /vol/ros/map.json
  echo 1 > /fake/export
  [ $w = docked ] || echo "0 MOWING" > /fake/mower
  status switch_os openmower export
  alone os os_switch openmower
  echo 1 > /fake/mower
  case $w in
  out) [ "$(get os)" = "error not_docked" ] && running mowbite-os && [ -z "$(get switch_os)" ] && [ -n "$(get os_ran)" ] || bad "os: on after a stop with a failed export and the mower out: $(get os), $(get switch_os)" ;;
  docked) [ "$(get os | cut -d' ' -f1,3-)" = "back old" ] && on_om || bad "os: on after a stop with a failed export in the dock: $(get os)" ;;
  esac
done
echo "$os_map" > /fake/os_map
report '{"kind": "drawn"}'
# the board's own sounds from the OS: nothing to do (no board_sounds, null, own, no answer), back within 60 s, said when
# the OS turns sound.speaker away or they don't come back in time
for w in none null own silent back refused never; do
  (
    echo 0 > /tmp/t
    up() { cat /tmp/t; }
    sleep() { echo $(($(cat /tmp/t) + $1)) > /tmp/t; }
    l() { printf '{"jsonrpc":"2.0","result":{"sounds":[]%s},"id":"x"}\n' "$1"; }
    os_rpc() {
      case $1 in
      sound.list)
        if [ -e /tmp/own_at ] && [ "$(cat /tmp/t)" -ge "$(cat /tmp/own_at)" ]; then l ',"board_sounds":"own"'; else cat /tmp/sl 2> /dev/null; fi
        ;;
      sound.speaker)
        echo "$2" >> /tmp/sc
        if [ "$w" = refused ]; then echo '{"jsonrpc":"2.0","error":{"code":-32004,"message":"held"},"id":"x"}'; else l ',"board_sounds":"pending"'; fi
        ;;
      esac
    }
    rm -f /tmp/sl /tmp/sc /tmp/own_at
    case $w in
    none) l '' > /tmp/sl ;;
    null) l ',"board_sounds":null' > /tmp/sl ;;
    own) l ',"board_sounds":"own"' > /tmp/sl ;;
    silent) ;;
    *) l ',"board_sounds":"quiet"' > /tmp/sl ;;
    esac
    [ $w = back ] && echo 6 > /tmp/own_at
    status os_sounds quiet
    os_sounds
    t=$(cat /tmp/t)
    case $w in
    none | null | own | silent) [ ! -e /tmp/sc ] && [ -z "$(get os_sounds)" ] || bad "os: sounds ($w) touched: $(cat /tmp/sc 2> /dev/null), $(get os_sounds)" ;;
    back) [ "$(cat /tmp/sc)" = '{"present":false}' ] && [ -z "$(get os_sounds)" ] && [ "$t" -ge 6 ] && [ "$t" -lt 60 ] || bad "os: sounds not back: $(get os_sounds) at $t" ;;
    refused) [ "$(get os_sounds)" = quiet ] && [ "$t" = 0 ] || bad "os: sound.speaker turned away not said: $(get os_sounds) at $t" ;;
    never) [ "$(get os_sounds)" = quiet ] && [ "$t" -ge 60 ] && [ "$t" -le 62 ] || bad "os: sounds that don't come back: $(get os_sounds) at $t" ;;
    esac
    exit "$fails"
  ) || fails=$?
done
rm -f /tmp/t /tmp/sl /tmp/sc /tmp/own_at
# what the OS says against the way back: its alarm on (moved, taken) and a hold that still runs turn it away, a hold
# that ran out not; an emergency turns it away, with anyway too until it stood OS_STUCK s unbroken; an OS that answers
# neither (asked twice) or doesn't know them doesn't. one of the two without an answer is asked once more by itself. an
# OS before api 117 (old_) answers system.hold with an error: its hold from mowbite/hold, its emergency from robot_state
OS_RETRY=0
r() { printf '{"jsonrpc":"2.0","result":%s,"id":"x"}\n' "$1"; }
state='"current_state":"IDLE","is_charging":1,"battery_percentage":0.8'
for w in moved taken held ran emergency young stuck plain mute unknown late_moved late_held old_none old_held old_ran old_emergency old_flag old_plain old_stuck mute_emergency; do
  os_again
  exports
  r '{"state":"none"}' > /fake/os_alarm.get
  r '{"hold_until":0,"emergency_reason":0}' > /fake/os_system.hold
  how=openmower
  case $w in
  moved | taken) r "{\"state\":\"$w\",\"since\":1}" > /fake/os_alarm.get ;;
  held) r "{\"hold_until\":$(($(now) + 600)),\"emergency_reason\":0}" > /fake/os_system.hold ;;
  ran) r "{\"hold_until\":$(($(now) - 5)),\"emergency_reason\":0}" > /fake/os_system.hold ;;
  emergency) r '{"hold_until":0,"emergency_reason":8}' > /fake/os_system.hold ;;
  young | stuck | plain)
    r '{"hold_until":0,"emergency_reason":8}' > /fake/os_system.hold
    status os_emergency "$(($(now) - $([ $w = young ] && echo 500 || echo 700)))" 600
    [ $w = plain ] || how=anyway
    ;;
  mute) rm /fake/os_alarm.get /fake/os_system.hold ;;
  unknown) echo '{"jsonrpc":"2.0","error":{"code":-32601,"message":"Method not found"},"id":"x"}' | tee /fake/os_alarm.get > /fake/os_system.hold ;;
  old_* | mute_emergency)
    # shellcheck disable=SC2030
    echo '{"jsonrpc":"2.0","error":{"code":-32602,"message":"seconds: a whole number from 0 to 7200"},"id":"x"}' > /fake/os_system.hold
    case $w in
    old_held) echo "{\"until\": $(($(now) + 600))}" > /fake/os_hold ;;
    old_ran) echo "{\"until\": $(($(now) - 5))}" > /fake/os_hold ;;
    old_emergency | old_plain | old_stuck) echo "{$state,\"emergency\":1,\"emergency_reason\":8}" > /fake/state ;;
    old_flag) echo "{$state,\"emergency\":true,\"emergency_reason\":0}" > /fake/state ;;
    mute_emergency) rm /fake/os_system.hold && echo "{$state,\"emergency\":1,\"emergency_reason\":8}" > /fake/state ;;
    esac
    case $w in old_plain | old_stuck) status os_emergency "$(($(now) - 700))" 600 ;; esac
    [ $w != old_stuck ] || how=anyway
    ;;
  late_moved) r '{"state":"moved","since":1}' > /fake/os_alarm.get && : > /fake/os_alarm.get.late ;;
  late_held) r "{\"hold_until\":$(($(now) + 600)),\"emergency_reason\":0}" > /fake/os_system.hold && : > /fake/os_system.hold.late ;;
  esac
  : > /fake/calls
  alone os os_switch $how
  rm -f /fake/os_hold
  echo "{$state,\"emergency\":0,\"emergency_reason\":0}" > /fake/state
  case $w in
  moved | taken | held | emergency | young | plain | late_moved | late_held | old_held | old_emergency | old_flag | old_plain | mute_emergency)
    want=${w#late_}
    want=${want#old_}
    case $want in moved | taken) want=alarm ;; young | plain | flag | mute_emergency) want=emergency ;; esac
    [ "$(get os | cut -d' ' -f1,2)" = "error $want" ] && running mowbite-os && [ -z "$(get switch_os)" ] && ! called '^exec' ||
      bad "os: back with $w on the OS: $(get os), $(get switch_os)"
    [ $w != late_moved ] || [ "$(grep -c '^rpc alarm.get' /fake/calls) $(grep -c '^rpc system.hold' /fake/calls)" = "2 1" ] ||
      bad "os: only the one without an answer asked once more: $(grep -c '^rpc' /fake/calls)"
    ;;
  *)
    [ "$(get os | cut -d' ' -f1)" = back ] && on_om && [ -z "$(get os_emergency)" ] || bad "os: not back with $w: $(get os), $(get os_emergency)"
    [ $w != mute ] || [ "$(grep -c '^rpc alarm.get' /fake/calls)" = 2 ] || bad "os: an OS without an answer not asked twice: $(grep -c '^rpc alarm.get' /fake/calls)"
    ;;
  esac
  [ $w != emergency ] || { [ -n "$(get os_emergency)" ] && [ "$(get os | cut -d' ' -f3)" = "$(get os_emergency | cut -d' ' -f1)" ]; } ||
    bad "os: the emergency's time not noted: $(get os), $(get os_emergency)"
done
# its time kept while it stands (an OS without an answer keeps it), gone with an answer without it; back anyway only
# through the interface once it stood long enough
cp -p /fake/on_os /st/status
for c in mowbite-os mowbite-mosquitto; do echo running > "/fake/c/$c/status"; done
r '{"hold_until":0,"emergency_reason":8}' > /fake/os_system.hold
status os_emergency 100 600
os_safety
[ "$(get os_emergency)" = "100 600" ] || bad "os: the emergency's first time not kept: $(get os_emergency)"
rm /fake/os_system.hold
cp /fake/state /fake/state.x && : > /fake/state
os_safety
mv /fake/state.x /fake/state
[ "$(get os_emergency)" = "100 600" ] || bad "os: the emergency's time gone without an answer: $(get os_emergency)"
r '{"hold_until":0,"emergency_reason":0}' > /fake/os_system.hold
os_safety
[ -z "$(get os_emergency)" ] || bad "os: an emergency kept after it was reset: $(get os_emergency)"
# (an OS before api 117: as its robot_state says it, kept while none comes in)
echo '{"jsonrpc":"2.0","error":{"code":-32602,"message":"x"},"id":"x"}' > /fake/os_system.hold
for w in stands none reset; do
  status os_emergency 100 600
  case $w in
  stands) echo "{$state,\"emergency\":1,\"emergency_reason\":8}" > /fake/state ;;
  none) : > /fake/state ;;
  reset) echo "{$state,\"emergency\":0,\"emergency_reason\":0}" > /fake/state ;;
  esac
  os_safety
  case $w in reset) want= ;; *) want="100 600" ;; esac
  [ "$(get os_emergency)" = "$want" ] || bad "os: the emergency of an OS before api 117 ($w): $(get os_emergency)"
done
# (one only seen at a look isn't timed, it may be reset and come again unseen: its time is the first the way back was
# turned away for it, back anyway counts from there)
r '{"hold_until":0,"emergency_reason":8}' > /fake/os_system.hold
os_safety
[ -z "$(get os_emergency)" ] || bad "os: an emergency timed at a look: $(get os_emergency)"
r '{"state":"none"}' > /fake/os_alarm.get
alone os os_switch anyway
[ "$(get os | cut -d' ' -f1,2)" = "error emergency" ] && [ "$(get os | cut -d' ' -f3)" = "$(get os_emergency | cut -d' ' -f1)" ] && running mowbite-os ||
  bad "os: back anyway with an emergency never turned away before: $(get os), $(get os_emergency)"
status os_emergency
# (the interface on the clock as it is)
for t in 500 700; do
  rm -f "$REQ"
  status os_emergency "$(($(date +%s) - t))" 600
  cgi switch=anyway
  if [ $t = 700 ]; then grep -qx 'switch anyway' "$REQ" 2> /dev/null || bad "cgi: back anyway not taken"; else [ ! -s "$REQ" ] || bad "cgi: back anyway after $t s"; fi
done
rm -f "$REQ" /fake/os_alarm.get /fake/os_system.hold
status os_emergency
# an OS that says nothing about the mower (it hangs, or its broker is gone): said, back only with a second tap and
# without its map. not while it says where the mower is, not without having been said before. that tap is good once: on
# after a stop halfway, or tapped again after it couldn't be stopped, all of it is asked again, and what's against it
# leaves the OS on with the way back offered
on_asked() { on_still && ! called '^exec'; }
for w in silent broker blind anyway drives resumed resumed_plain resumed_docked resumed_drives resumed_alarm resumed_busy stuck; do
  os_again
  echo '{"areas":["front"]}' > /vol/ros/map.json
  echo 0 > /fake/export
  report ''
  how=anyway
  echo "0 unknown" > /fake/mower
  case $w in
  silent) how=openmower ;;
  broker) how=openmower && : > /fake/mower ;;
  anyway) status os error silent ;;
  drives) status os error silent && echo "0 MOWING" > /fake/mower ;;
  resumed*)
    # (as after a way there that failed and an OS that couldn't be stopped: nothing offered)
    status switch_os openmower stop old silent
    status os_switch
    status os error silent
    how=openmower
    case $w in
    *_plain) status switch_os openmower stop map ;;
    *_docked | *_alarm | *_busy) echo 1 > /fake/mower ;;
    *_drives) echo "0 MOWING" > /fake/mower ;;
    esac
    [ $w != resumed_alarm ] || r '{"state":"taken","since":1}' > /fake/os_alarm.get
    [ $w != resumed_busy ] || echo 2 > /fake/export
    ;;
  stuck) status os error silent && : > /fake/os_stop_fail ;;
  esac
  : > /fake/calls
  if [ $w = resumed ]; then alone os os_resume; else alone os os_switch $how; fi
  echo 1 > /fake/mower
  rm -f /fake/os_alarm.get /fake/os_stop_fail
  case $w in
  silent | broker | blind | resumed | resumed_plain) [ "$(get os)" = "error silent" ] && on_asked || bad "os: an OS without an answer ($w): $(get os), $(get switch_os)" ;;
  anyway)
    [ "$(get os | cut -d' ' -f1,3-)" = "back old silent" ] && on_om && no_notes && ! running mowbite-os && ! called '^exec' &&
      [ "$(cat /vol/ros/map.json)" = '{"areas":["front"]}' ] || bad "os: not back from an OS without an answer ($w): $(get os), $(policies)"
    ;;
  drives | resumed_drives) [ "$(get os)" = "error not_docked" ] && on_asked || bad "os: back though the mower drives ($w): $(get os), $(get switch_os), $(get os_switch)" ;;
  resumed_alarm) [ "$(get os)" = "error alarm" ] && on_asked || bad "os: on with its alarm on: $(get os), $(get switch_os)" ;;
  resumed_busy) [ "$(get os)" = "error busy" ] && on_still || bad "os: busy after a stop, no way back offered: $(get os), $(get os_switch)" ;;
  stuck) [ "$(get os)" = "error stop" ] && on_asked || bad "os: one that can't be stopped, no way back offered: $(get os), $(get switch_os)" ;;
  resumed_docked) [ "$(get os | cut -d' ' -f1,3-)" = "back map" ] && on_om || bad "os: on in the dock without its map: $(get os)" ;;
  esac
done
# (said until it answers again)
cp -p /fake/on_os /st/status
status os error silent
echo "0 unknown" > /fake/mower
os_safety
[ "$(get os)" = "error silent" ] || bad "os: an OS without an answer no longer said: $(get os)"
echo "0 MOWING" > /fake/mower
os_safety
[ -z "$(get os)" ] || bad "os: still said to be silent though it answers: $(get os)"
echo 1 > /fake/mower
cp -p /fake/on_os /st/status
rm -f "$REQ"
cgi switch=anyway
[ ! -s "$REQ" ] || bad "cgi: back anyway without a reason"
status os error silent
cgi switch=anyway
grep -qx 'switch anyway' "$REQ" 2> /dev/null || bad "cgi: back from an OS without an answer not taken"
rm -f "$REQ"
# the count off on the OS: off here too once it's really going back, the other settings as they are. on there, without
# an answer or an os before it knew that: as it was, never on by itself
cp "$CONF" /tmp/conf.was
for w in off off_failed off_busy on on_off none old; do
  os_again
  exports
  echo 1 > /fake/mower
  { cat /tmp/conf.was; echo "at 04:00"; } > "$CONF"
  [ $w != on_off ] || echo "count 0" >> "$CONF"
  case $w in
  off*) r '{"enabled":false}' > /fake/os_count ;;
  on*) r '{"enabled":true}' > /fake/os_count ;;
  none) rm -f /fake/os_count ;;
  old) echo '{"jsonrpc":"2.0","error":{"code":-32601,"message":"x"},"id":"x"}' > /fake/os_count ;;
  esac
  [ $w != off_failed ] || echo 1 > /fake/export
  [ $w != off_busy ] || echo 2 > /fake/export
  echo x > "$STATE/count_id"
  : > /fake/calls
  alone os os_switch openmower
  want=1
  case $w in off | off_failed | on_off) want=0 ;; esac
  [ "$(conf count 1)" = $want ] && [ "$(conf at '')" = 04:00 ] && [ "$(conf os_model '')" = "$(sed -n 's/^os_model //p' /tmp/conf.was)" ] ||
    bad "os: the count after the way back ($w): $(tr '\n' '|' < "$CONF")"
  [ "$(first '^rpc count.get')" -lt "$(first '^exec')" ] || bad "os: the count asked after the export ($w)"
  case $w in off | off_failed) [ ! -e "$STATE/count_id" ] || bad "os: not counted, but its id kept ($w)" ;; esac
done
cp /tmp/conf.was "$CONF"
rm -f /fake/os_count "$STATE/count_id"
# OpenMower that doesn't come back: noted, a tap goes on
cp -p /fake/on_os /st/status
for c in om omq pl mb; do echo no > "/fake/c/$c/policy"; echo exited > "/fake/c/$c/status"; done
echo 1 > /fake/export
: > /fake/om_nostart
alone os os_switch openmower
[ "$(get os)" = "error back" ] && [ "$(get switch_os)" = "openmower start old" ] || bad "os: OpenMower not back, but: $(get os), $(get switch_os)"
rm /fake/om_nostart
alone os os_switch openmower
[ "$(get os | cut -d' ' -f1,3-)" = "back old" ] && on_om && no_notes || bad "os: the tap after didn't go on: $(get os)"
# back on OpenMower: the OS's image offered to make room only while nothing of the OS goes on, deleted with its
# containers only with the mower still, its stack's files kept
# an image whose id looks like a number
(
  check_room() { printf 'img 012e00000001 1 r/n:1 rollback\nimg 5580e1803025 1 r/n:2 unused\n' > "$STATE/room"; }
  docker() { echo "docker $*" >> /fake/calls; }
  : > /fake/calls
  room_free img 5580e1803025
  [ "$(get freed | cut -d' ' -f1,2)" = "img:5580e1803025 done" ] && [ "$(grep -c '^docker rmi' /fake/calls)" = 1 ] && grep -qx 'docker rmi r/n:2' /fake/calls ||
    bad "an image with an id like a number not deleted: $(get freed), $(cat /fake/calls)"
  room_free img 12e000000001
  [ "$(get freed | cut -d' ' -f1,2,4)" = "img:12e000000001 refused gone" ] || bad "another image taken for it: $(get freed)"
  exit "$fails"
) || fails=$?
echo '<none> sha256:os' > /fake/rows/r_os
(
  check_room() { { echo "cache 0"; for i in $(os_spare); do echo "img ${i#sha256:} 241172480 r/os:t1 os"; done; } > "$STATE/room"; }
  [ "$(os_spare)" = sha256:os ] || bad "os: its image not offered back on OpenMower: $(os_spare)"
  for w in busy nokeep running om; do
    (
      case $w in
      busy) status switch_os openmower start ;;
      nokeep) status nokeep_openmower x ;;
      running) echo running > /fake/c/mowbite-os/status ;;
      om) echo exited > /fake/c/om/status ;;
      esac
      [ -z "$(os_spare)" ] || bad "os: its image offered with $w"
      exit "$fails"
    ) || fails=$?
    status switch_os
    status nokeep_openmower
    echo exited > /fake/c/mowbite-os/status
    echo running > /fake/c/om/status
  done
  echo "0 MOWING" > /fake/mower
  : > /fake/calls
  room_free img os
  [ "$(get freed | cut -d' ' -f1,2,4)" = "img:os refused not_docked" ] && [ -d /fake/c/mowbite-os ] && id_of r/os:t1 > /dev/null ||
    bad "os: its image deleted while the mower isn't still: $(get freed)"
  echo 1 > /fake/mower
  room_free all
  id_of r/os:t1 > /dev/null || bad "os: its image deleted with all of it"
  room_free img os
  [ "$(get freed | cut -d' ' -f1,2)" = "img:os done" ] && [ ! -d /fake/c/mowbite-os ] && [ ! -d /fake/c/mowbite-mosquitto ] &&
    ! id_of r/os:t1 > /dev/null && [ -s /stacks/mowbite-os/compose.yaml ] && [ -s /stacks/mowbite-os/.env ] && on_om ||
    bad "os: its image not deleted: $(get freed), $(echo /fake/c/*)"
  exit "$fails"
) || fails=$?

# the way there given up: the OS not as it should, its pull, a broker that stays, the dock, the schedule
for w in health halt info emergency calm pull up broker not_docked schedule stop; do
  os_fresh
  case $w in
  health) echo unhealthy > /fake/os_health ;;
  halt) echo 'MOWBITE_OS_HALT reason=SCHEMA_NEWER' > /fake/os_log ;;
  info) : > /fake/no_info ;;
  emergency) echo '{"current_state":"IDLE","emergency_reason":4098,"battery_percentage":0.8}' > /fake/state ;;
  calm) echo '{"current_state":"IDLE","emergency_reason":1,"battery_percentage":0.8}' > /fake/state ;;
  pull) os_away && : > /fake/pull_fail ;;
  up) : > /fake/up_fail ;;
  broker) : > /fake/foreign ;;
  not_docked) echo "0 MOWING" > /fake/mower ;;
  schedule) echo 2000 > /fake/soon ;;
  stop) : > /fake/stop_fail ;;
  esac
  alone os os_switch os
  rm -f /fake/soon /fake/stop_fail
  case $w in
  calm) [ "$(get os | cut -d' ' -f1)" = switched ] || bad "os: another bit took for one that stops it: $(get os)" ;;
  pull | not_docked | schedule)
    [ "$(get os | cut -d' ' -f1,2)" = "error $w" ] && on_om && no_notes && ! called '^stop' || bad "os: $w, but: $(get os), $(policies)"
    ;;
  broker | stop) [ "$(get os)" = "error $w" ] && on_om && no_notes || bad "os: $w, but: $(get os), $(policies)" ;;
  *)
    case $w in up) w=start ;; esac
    [ "$(get os)" = "rolled_back $w" ] && on_om && no_notes && ! running mowbite-os || bad "os: $w, but: $(get os), $(policies)"
    ;;
  esac
  echo 1 > /fake/mower
done

# the battery and the board's firmware: nothing pulled or stopped, and nothing stopped when it changes meanwhile
for w in battery nobattery half fw label nolabel drain fw_late; do
  os_fresh
  os_away
  case $w in
  battery) echo '{"current_state":"IDLE","is_charging":1,"battery_percentage":0.49}' > /fake/state ;;
  nobattery) echo '{"current_state":"IDLE","is_charging":1}' > /fake/state ;;
  half) echo '{"current_state":"IDLE","is_charging":1,"emergency_reason":0,"battery_percentage":0.5}' > /fake/state ;;
  fw) : > /fake/fw_blocked ;;
  label) echo 2 > /fake/os_fw ;;
  nolabel) : > /fake/os_fw ;;
  drain | fw_late) : > "/fake/$w" ;;
  esac
  alone os os_switch os
  case $w in
  half) [ "$(get os | cut -d' ' -f1)" = switched ] || bad "os: not switched at 50 %: $(get os)" ;;
  battery | nobattery | fw | label | nolabel)
    case $w in *battery) x="battery 50" ;; *) x=firmware ;; esac
    [ "$(get os)" = "error $x" ] && on_om && no_notes && ! called '^stop' && ! called '^pull' || bad "os: $w, but: $(get os), $(policies)"
    ;;
  *)
    case $w in drain) x="battery 50" ;; *) x=firmware ;; esac
    [ "$(get os)" = "error $x" ] && called '^pull' && on_om && no_notes && ! called '^stop' || bad "os: $w meanwhile, but: $(get os), $(policies)"
    ;;
  esac
done

# a planner built on OpenMower's version before stops with it too
os_fresh
os_away
(
  base_of() { [ "$1" = pl ] && echo r/om:before; }
  alone os os_switch os
)
[ "$(get os | cut -d' ' -f1)" = switched ] && [ "$(cat /fake/c/pl/status)" = exited ] || bad "os: a planner on OpenMower's version before left running: $(get os), $(policies)"

# given up and OpenMower not back: a tap goes on from where it got to, its broker running already
os_fresh
os_away
echo unhealthy > /fake/os_health
: > /fake/om_nostart
alone os os_switch os
rm -f /fake/om_nostart /fake/os_health
[ "$(get os)" = "error back" ] && [ "$(get switch_os)" = "openmower start old" ] && running omq && [ -z "$(get os_switch)" ] ||
  bad "os: given up, OpenMower not back, but: $(get os), $(get switch_os), offer $(get os_switch)"
alone os os_switch openmower
[ "$(get os | cut -d' ' -f1,3-)" = "back old" ] && on_om && no_notes || bad "os: the tap after a way there given up didn't go on: $(get os), $(get switch_os)"

# stopped while it went back: back on from there, not on to the OS
os_fresh
os_away
echo unhealthy > /fake/os_health
(
  os_om_up() { exit 0; }
  alone os os_switch os
)
rm -f /fake/os_health
[ "$(get switch_os)" = "os back rolled_back health" ] || bad "os: going back not noted: $(get switch_os)"
alone os os_resume
[ "$(get os)" = "rolled_back health" ] && on_om && no_notes && ! running mowbite-os || bad "os: not back on after a stop going back: $(get os), $(policies)"

# with OpenMower deleted first: its containers removed, its image and what's built on it deleted, back from its registry
os_fresh
os_away
echo 1000 > /fake/free
big_sizes
alone os os_switch os
[ "$(get os | cut -d' ' -f1)" = switched ] && [ ! -d /fake/c/om ] && [ ! -d /fake/c/pl ] && ! grep -q '^sha256:om \|^sha256:pl ' /fake/layers ||
  bad "os: not switched with OpenMower deleted: $(get os), $(policies)"
[ "$(get os_drop | cut -d' ' -f1,2)" = "r/om@sha256:dom r/om:edge" ] && [ -n "$(get gone_openmower)" ] && [ -n "$(get gone_planner)" ] || bad "os: its way back not noted"
[ "$(get os_deletes)" = r/pl:edge ] || bad "os: what's deleted with OpenMower not said: $(get os_deletes)"
[ "$(first 'compose om .*rm')" -lt "$(first '^rmi')" ] && [ "$(first '^rmi')" -lt "$(first '^pull r/os:t1')" ] || bad "os: deleted in the wrong order"
exports
echo r/om@sha256:dom > /fake/reg_gone
alone os os_switch openmower
rm /fake/reg_gone
[ "$(get os)" = "error registry" ] && running mowbite-os && [ -z "$(get switch_os)" ] || bad "os: back without OpenMower in its registry: $(get os)"
exports
: > /fake/calls
alone os os_switch openmower
[ "$(get os | cut -d' ' -f1,3-)" = "back map" ] && running om && running pl && running omq && running mb && no_notes ||
  bad "os: not back with OpenMower from its registry: $(get os), $(policies)"
[ "$(first '^rmi r/os:t1')" -lt "$(first '^pull r/om@sha256:dom')" ] || bad "os: OpenMower downloaded next to the OS's image: $(grep '^rmi\|^pull' /fake/calls | tr '\n' '|')"
[ "$(first '^pull r/om@sha256:dom')" -lt "$(first 'compose om .*--no-start')" ] && [ "$(cat /vol/ros/map.json)" = "$os_map" ] ||
  bad "os: OpenMower not made again with the OS's map: $(grep '^pull\|compose' /fake/calls | tr '\n' '|')"
[ "$(first '^build pl')" -lt "$(first '^start om$')" ] || bad "os: the planner not built before OpenMower"
# OpenMower made again and not started yet: its broker answers, it doesn't (0 unknown), the planner built all the same.
# its broker not answering: not built, OpenMower not back, a tap goes on once it answers
for w in quiet mute; do
  os_fresh
  os_away
  echo 1000 > /fake/free
  big_sizes
  alone os os_switch os
  exports
  : > /fake/calls
  [ "$w" = quiet ] || : > /fake/mute
  (
    # (OM_PLANNER=external: OpenMower up only with the planner)
    seen() {
      echo "seen $1 $2" >> /fake/calls
      running "$(box "$1")" && { [ "$1" != openmower ] || running pl; }
    }
    mower() { if running om || running mowbite-os; then cat /fake/mower; elif [ ! -e /fake/mute ] && running omq; then echo "0 unknown"; fi; }
    os_broker() { [ ! -e /fake/mute ] && running omq; }
    alone os os_switch openmower
    if [ "$w" = mute ]; then
      [ "$(get os)" = "error back" ] && ! called '^build pl' || bad "os: back with a broker that doesn't answer: $(get os), $(policies)"
      rm /fake/mute
      : > /fake/calls
      alone os os_switch openmower
    fi
  )
  [ "$(get os | cut -d' ' -f1,3-)" = "back map" ] && running om && running pl && [ "$(first '^build pl')" -lt "$(first '^start om$')" ] ||
    bad "os: $w, the planner not built on OpenMower made again: $(get os), $(policies)"
done
rm -f /fake/mute
# a planner that doesn't run on OpenMower made again: removed again, its note kept
os_fresh
os_away
echo 1000 > /fake/free
big_sizes
alone os os_switch os
exports
: > /fake/nostart_planner
alone os os_switch openmower
rm -f /fake/nostart_planner
[ "$(get os | cut -d' ' -f1)" = back ] && running om && [ "$(get planner)" = "error gone" ] && [ ! -e /fake/c/pl ] && [ -n "$(get gone_planner)" ] ||
  bad "os: a planner that doesn't run after the way back: $(get os), planner $(get planner), $(policies)"
# given up before anything was deleted: the planner as it was, not taken as built again
os_fresh
os_away
echo 1000 > /fake/free
big_sizes
: > /fake/stop_fail
(
  build_done() { : > /fake/built; }
  alone os os_switch os
)
rm /fake/stop_fail
[ "$(get os)" = "error stop" ] && on_om && no_notes && [ -z "$(get planner)" ] && [ ! -e /fake/built ] || bad "os: given up before the delete, but: $(get os), planner $(get planner), $(policies)"
# a pull that fails once OpenMower is deleted: OpenMower back from its registry
os_fresh
os_away
echo 1000 > /fake/free
big_sizes
(
  os_clear() { : > /fake/pull_fail; }
  alone os os_switch os
)
rm -f /fake/pull_fail
[ "$(get os)" = "rolled_back pull" ] && running om && no_notes || bad "os: a pull that failed after the delete, but: $(get os), $(policies)"

# on the OS with OpenMower's image kept: that offered to make room while nothing goes on, deleted only with the mower
# still and its version in its registry, as with OpenMower deleted first then, the way back only with room for it
os_fresh
big_sizes
alone os os_switch os
exports
(
  check_room() { { echo "cache 0"; om_spare | while read -r i b; do echo "img ${i#sha256:} $b r/om:edge openmower"; done; } > "$STATE/room"; }
  [ "$(get os | cut -d' ' -f1)" = switched ] && [ "$(om_spare)" = "sha256:om 5800000000" ] || bad "os: OpenMower's image not offered on the OS: $(get os), $(om_spare)"
  for w in busy drop nokeep os om; do
    (
      case $w in
      busy) status switch_os openmower export ;;
      drop) status os_drop x ;;
      nokeep) status nokeep_openmower x ;;
      os) echo exited > /fake/c/mowbite-os/status ;;
      om) echo running > /fake/c/om/status ;;
      esac
      [ -z "$(om_spare)" ] || bad "os: OpenMower's image offered with $w"
      exit "$fails"
    ) || fails=$?
    status switch_os
    status os_drop
    status nokeep_openmower
    echo running > /fake/c/mowbite-os/status
    echo exited > /fake/c/om/status
  done
  echo "0 MOWING" > /fake/mower
  room_free img om
  [ "$(get freed | cut -d' ' -f1,2,4)" = "img:om refused not_docked" ] && [ -d /fake/c/om ] && [ -z "$(get os_drop)" ] ||
    bad "os: OpenMower's image deleted while the mower isn't still: $(get freed)"
  echo 1 > /fake/mower
  echo r/om@sha256:dom > /fake/reg_gone
  room_free img om
  rm /fake/reg_gone
  [ "$(get freed | cut -d' ' -f1,2,4)" = "img:om refused registry" ] && [ -d /fake/c/om ] && [ -z "$(get os_drop)$(get gone_openmower)" ] ||
    bad "os: OpenMower's image deleted without its version in its registry: $(get freed)"
  # (what's built on it looked up only when it's deleted: github not answering then turns it down)
  (
    want_of() { return 1; }
    [ -n "$(om_spare)" ] || bad "os: OpenMower's image not offered while github doesn't answer"
    room_free img om
    [ "$(get freed | cut -d' ' -f1,2,4)" = "img:om refused github" ] && [ -d /fake/c/om ] && [ -d /fake/c/pl ] &&
      [ -z "$(get os_drop)$(get gone_openmower)$(get gone_planner)" ] || bad "os: OpenMower's image deleted without github: $(get freed)"
    exit "$fails"
  ) || fails=$?
  # (the way back's note that can't be written: nothing deleted, none of the notes kept)
  (
    status_set() {
      local key="$1"
      shift
      [ "$key" != os_drop ] || [ $# -eq 0 ] || return 1
      sed -i "/^$key /d" "$STATUS"
      [ $# -eq 0 ] || echo "$key $*" >> "$STATUS"
    }
    room_free img om
    [ "$(get freed | cut -d' ' -f1,2,4)" = "img:om refused keep" ] && [ -d /fake/c/om ] && [ -d /fake/c/pl ] &&
      [ -z "$(get os_drop)$(get gone_openmower)$(get gone_planner)" ] || bad "os: OpenMower's image deleted without its way back noted: $(get freed)"
    exit "$fails"
  ) || fails=$?
  room_free img 0123456789ab
  [ "$(get freed | cut -d' ' -f1,2,4)" = "img:0123456789ab refused gone" ] || bad "os: one not on the list said deleted: $(get freed)"
  room_free all
  [ -d /fake/c/om ] && grep -q '^sha256:om ' /fake/layers || bad "os: OpenMower's image deleted with all of it"
  : > /fake/calls
  room_free img om
  [ "$(get freed | cut -d' ' -f1,2)" = "img:om done" ] && [ ! -d /fake/c/om ] && [ ! -d /fake/c/pl ] && ! grep -q '^sha256:om \|^sha256:pl ' /fake/layers &&
    [ "$(get os_drop | cut -d' ' -f1,2)" = "r/om@sha256:dom r/om:edge" ] && [ -n "$(get gone_openmower)" ] && [ -n "$(get gone_planner)" ] &&
    running mowbite-os && [ -n "$(get os_ran)" ] || bad "os: OpenMower's image not deleted for its way back: $(get freed), $(get os_drop), $(echo /fake/c/*)"
  exit "$fails"
) || fails=$?
# (its version needs 2174 MB: 900 free and the OS's image aren't enough, 1000 and it are)
echo 900 > /fake/free
alone os os_switch openmower
[ "$(get os)" = "error room 2174 2139" ] && running mowbite-os && [ -z "$(get switch_os)" ] && [ -n "$(get os_drop)" ] ||
  bad "os: back without room for OpenMower's version: $(get os), $(get switch_os)"
echo 1000 > /fake/free
: > /fake/calls
alone os os_switch openmower
[ "$(get os | cut -d' ' -f1,3-)" = "back map" ] && running om && running pl && running omq && running mb && no_notes ||
  bad "os: not back after OpenMower's image was deleted on the OS: $(get os), $(policies)"

# stopped halfway: before anything stopped given up, from its step on else
os_fresh
os_away
status os_image r/os:t1 - 2174 import
status switch_os os pull
alone os os_resume
[ "$(get os)" = "error interrupted" ] && on_om && no_notes || bad "os: a stop before the stop, but: $(get os)"
os_fresh
(
  os_seen() { echo exited > /fake/c/mowbite-os/status; exit 0; }
  alone os os_switch os
)
[ "$(get switch_os)" = "os wait" ] || bad "os: not left in its step: $(get switch_os)"
echo running > /fake/c/mowbite-os/status
alone os os_resume
[ "$(get os | cut -d' ' -f1)" = switched ] && [ -z "$(get switch_os)" ] || bad "os: not on from its step: $(get os)"
os_fresh
status switch_os os stop
status os_image r/os:t1 sha256:os 0 import
mkdir -p "$STATE/os.new"
echo "0 MOWING" > /fake/mower
alone os os_resume
[ "$(get os | cut -d' ' -f1)" = error ] && on_om && no_notes || bad "os: on while the mower drives: $(get os)"
# the way back with an OS that can't be stopped: on it as before, tapped again. on after a stop halfway there with the
# OS still running: idle in the dock asked again, its map exported anew
os_fresh
os_away
alone os os_switch os
exports '{"areas":[{"type":"mow","id":"old"}]}'
: > /fake/os_stop_fail
alone os os_switch openmower
rm /fake/os_stop_fail
[ "$(get os)" = "error stop" ] && on_still || bad "os: a stop that failed on the way back: $(get os), $(get switch_os)"
echo "0 MOWING" > /fake/mower
status switch_os openmower stop map
: > /fake/calls
alone os os_resume
[ "$(get os)" = "error not_docked" ] && on_still && ! called '^stop' ||
  bad "os: the OS stopped on the way back while the mower drives: $(get os), $(get switch_os)"
echo 1 > /fake/mower
echo '{"areas":[{"type":"mow","id":"new"}]}' > /fake/os_map
status switch_os openmower stop map
alone os os_resume
[ "$(get os | cut -d' ' -f1,3-)" = "back map" ] && on_om && no_notes && [ "$(cat /vol/ros/map.json)" = '{"areas":[{"type":"mow","id":"new"}]}' ] ||
  bad "os: not back with the map exported anew: $(get os), $(cat /vol/ros/map.json)"
# the OS running again before OpenMower starts: OpenMower stays off
os_fresh
os_away
alone os os_switch os
status switch_os openmower start old
: > /fake/calls
alone os os_resume
[ "$(get os)" = "error back" ] && running mowbite-os && ! running om && ! called '^start om$' || bad "os: OpenMower started next to the OS: $(get os), $(policies)"
# a step that can't be noted (a full disk): it stops, not the same step again and again
os_fresh
os_away
status os_image r/os:t1 - 2174 import
status switch_os os pull
status os_ran x
(
  n=0
  os_pull() {
    n=$((n + 1))
    [ "$n" -lt 5 ] || { : > /fake/looped; exit 3; }
  }
  os_on
)
[ ! -e /fake/looped ] && [ "$(get os)" = "error keep" ] && [ "$(get switch_os)" = "os pull" ] || bad "os: a step not noted, but: $(get os), looped $([ -e /fake/looped ] && echo yes)"
rm -f /fake/looped
# a robot_state there but its state not read: not taken for idle
os_fresh
echo '{"current_state":"idle_docked","is_charging":1}' > /fake/state
(
  eval "$(sed -n '/^mower() {/,/^}/p' /r/updater.sh)"
  [ "$(mower)" = "0 UNREADABLE" ] && ! quiet && ! docked
) || bad "os: a state not read taken for idle"
# cleared first: not an image built here
: > /fake/calls
(
  check_room() { printf 'img sha256:loc 1 r/loc:1 unused\nimg sha256:u 1 r/u:1 unused\n' > "$STATE/room"; }
  built_here() { [ "$1" = sha256:loc ] && return 0; return 1; }
  os_clear
)
called '^rmi r/u:1' && ! called '^rmi r/loc:1' || bad "os: cleared an image built here: $(grep '^rmi' /fake/calls | tr '\n' '|')"
fi

if on count; then
# the count: once a day with its id kept, the model picked or else HARDWARE_PLATFORM, the updater's release or commit,
# MowBite's version when it's a part here, nothing on a MowBite OS host or on the way there, nothing and its id deleted
# with the owner's count 0
printf '#!/bin/sh\ncase "$*" in *cgi-bin/version*) cat /fake/mb_version 2> /dev/null; exit ;; esac\nprintf "%%s\\n" "$*" >> /fake/count\n' > /fake/bin/wget
chmod +x /fake/bin/wget
rm -f "$STATE/count_id" "$STATE/count_day" /fake/count /fake/mb_version
status parts openmower:om:openmower
counted() {
  (
    os_host() { [ -e /fake/os_host ]; }
    url_of() { echo "http://mb$2"; }
    os_busy() { [ -e /fake/os_busy ]; }
    om_env_val() { [ "$1" = HARDWARE_PLATFORM ] && echo 2; }
    conf() { case $1 in os_model) cat /fake/os_model ;; count) cat /fake/count_on 2> /dev/null || echo "$2" ;; *) echo "$2" ;; esac; }
    count
    wait
  )
}
echo nx60i > /fake/os_model
status updater_release v1.5.2
# a new one waits first: MowBite's container may still turn it off
rm -f "$STATE/count_from"
counted
[ ! -e /fake/count ] && [ ! -e "$STATE/count_id" ] && [ ! -e "$STATE/count_day" ] && [ -s "$STATE/count_from" ] || bad "count: a new updater sent right away"
# (one counted before doesn't)
echo 0123456789abcdef0123456789abcdef > "$STATE/count_id"
counted
grep -qF 0123456789abcdef0123456789abcdef /fake/count || bad "count: one counted before waits"
rm -f "$STATE/count_id" "$STATE/count_day" /fake/count
echo $(($(now) - 1400)) > "$STATE/count_from"
counted
[ ! -e /fake/count ] || bad "count: sent before its time"
echo $(($(now) - 1500)) > "$STATE/count_from"
counted
counted
id=$(cat "$STATE/count_id")
[ ${#id} = 32 ] && [ "$(grep -c . /fake/count)" = 1 ] &&
  grep -qxF -- "-q -T 15 -O /dev/null --header Content-Type: application/json --post-data {\"id\":\"$id\",\"system\":\"openmower\",\"platform\":\"nx60i\",\"version\":\"1.5.2\",\"channel\":\"release\"} https://count.mowbite.com/v1/report" /fake/count ||
  bad "count: not once with the model picked: $(cat /fake/count)"
echo none > /fake/os_model
status updater_release
status updater_running abc1234 2026-12-09
rm "$STATE/count_day"
counted
[ "$(cat "$STATE/count_id")" = "$id" ] &&
  [ "$(tail -n1 /fake/count | sed 's/.*--post-data //')" = "{\"id\":\"$id\",\"system\":\"openmower\",\"platform\":\"2\",\"version\":\"abc1234\",\"channel\":\"main\"} https://count.mowbite.com/v1/report" ] ||
  bad "count: not with HARDWARE_PLATFORM and the commit, or a new id: $(tail -n1 /fake/count)"
# nothing known: unknown, the counter takes no empty value
status updater_running '?' 2026-12-09
rm "$STATE/count_day"
(
  om_env_val() { :; }
  os_host() { return 1; }
  conf() { echo "$2"; }
  count
  wait
)
tail -n1 /fake/count | grep -qF '"platform":"unknown","version":"unknown","channel":"main"}' ||
  bad "count: an empty value sent: $(tail -n1 /fake/count)"
rm "$STATE/count_day"
: > /fake/os_host
counted
[ "$(grep -c . /fake/count)" = 3 ] && [ ! -e "$STATE/count_day" ] && [ "$(get count)" = os ] || bad "count: sent from a MowBite OS host, or not said: $(get count)"
rm -f /fake/os_host
: > /fake/os_busy
counted
[ "$(grep -c . /fake/count)" = 3 ] && [ ! -e "$STATE/count_day" ] && [ -z "$(get count)" ] || bad "count: sent while the switch to MowBite OS is on its way"
rm -f /fake/os_busy
! grep -rqF "$id" "$STATE/log" "$STATE/status" 2> /dev/null || bad "count: its id in the log or the status"
# the owner's count 0: nothing sent, its id deleted
echo 0 > /fake/count_on
counted
[ "$(grep -c . /fake/count)" = 3 ] && [ ! -e "$STATE/count_id" ] || bad "count: sent or its id kept with count 0"
# with MowBite here its version along (without it left out, above): the one it says, without an answer the one it said
# last on this image, unknown for one that never said it or says more than the counter takes
rm -f /fake/count_on
echo yardforce_nx60i > /fake/os_model
counted
tail -n1 /fake/count | grep -qF '"platform":"yardforce_nx60i",' || bad "count: a model with an underscore not by its name: $(tail -n1 /fake/count)"
echo none > /fake/os_model
rm "$STATE/count_day"
mkdir -p /fake/c/mb
echo sha256:mb1 > /fake/c/mb/image
echo r/mb:latest > /fake/c/mb/ref
status parts openmower:om:openmower mowbite:mb:image
status mowbite_version
echo '{"version":"1.4.0-beta.21"}' > /fake/mb_version
counted
tail -n1 /fake/count | grep -qF '"channel":"main","app":"1.4.0-beta.21"}' || bad "count: MowBite's version not along: $(tail -n1 /fake/count)"
rm "$STATE/count_day" /fake/mb_version
counted
[ "$(grep -c . /fake/count)" = 6 ] && tail -n1 /fake/count | grep -qF '"channel":"main","app":"1.4.0-beta.21"}' ||
  bad "count: not the version MowBite said last: $(tail -n1 /fake/count)"
rm "$STATE/count_day"
status mowbite_version
counted
[ "$(grep -c . /fake/count)" = 7 ] && tail -n1 /fake/count | grep -qF '"channel":"main","app":"unknown"}' ||
  bad "count: not unknown for a MowBite that never said its version: $(tail -n1 /fake/count)"
rm "$STATE/count_day"
echo '{"version":"1000.2000.3000-aaaaaaaaaabbbbbbbbbbcccccccc"}' > /fake/mb_version
counted
[ "$(grep -c . /fake/count)" = 8 ] && tail -n1 /fake/count | grep -qF '"channel":"main","app":"unknown"}' ||
  bad "count: a version longer than the counter takes sent: $(tail -n1 /fake/count)"
rm -rf /fake/bin/wget /fake/os_model /fake/mb_version /fake/c/mb
status parts
status mowbite_version
fi

[ $fails = 0 ]
