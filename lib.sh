# shared by the updater (updater.sh), its own update (self.sh) and its interface (www/cgi-bin/updater): where things are,
# the settings, the status, the stacks, the parts. settings, status and log live in its own stack folder (.updater next
# to its compose.yaml): only it can write there, the page asks for them over http
OM=${OPENMOWER_CONTAINER:-open_mower_ros}
APP=${MOWBITE_CONTAINER:-mowbite}
PLANNER=${PLANNER_CONTAINER:-mowbite_planner}
# the labels a container is looked after by: mowbite.update=on, and mowbite.update.<key> for the rest
L=mowbite.update

# a container's compose label (project, project.working_dir, project.config_files, service), else as noted (gone_of)
label() {
  local v
  # (docker says an empty line for one that isn't there)
  if v=$(docker container inspect -f "{{index .Config.Labels \"com.docker.compose.$2\"}}" "$1" 2>/dev/null); then echo "$v"; else gone_label "$1" "$2"; fi
}
# a container's compose labels in one go: project|folder|compose files|env files
COMPOSE_LABELS='{{index .Config.Labels "com.docker.compose.project"}}|{{index .Config.Labels "com.docker.compose.project.working_dir"}}|{{index .Config.Labels "com.docker.compose.project.config_files"}}|{{index .Config.Labels "com.docker.compose.project.environment_file"}}'
# a container removed for OpenMower's update without a copy (gone_<part>): "<container> <image> <running|stopped> <its
# compose labels> <service> [<commit> <name> release|branch, what's built of it]"
gone_of() { awk -v c="$1" '$1 ~ /^gone_/ && $2 == c {sub(/^[^ ]* /, ""); print; exit}' "$STATUS" 2>/dev/null; }
gone() { [ -n "$(gone_of "$1")" ] && ! exists "$1"; }
# its notes, "gone_<part> <container>" a line
gone_list() { sed -n 's/^\(gone_[a-z0-9_]*\) \([^ ]*\) .*/\1 \2/p' "$STATUS" 2>/dev/null; }
gone_label() {
  local l n
  l=$(gone_of "$1")
  [ -n "$l" ] || return 1
  case $2 in
  service) echo "$l" | cut -d' ' -f5 && return ;;
  project) n=1 ;;
  project.working_dir) n=2 ;;
  project.config_files) n=3 ;;
  project.environment_file) n=4 ;;
  *) return 1 ;;
  esac
  echo "$l" | cut -d' ' -f4 | cut -d'|' -f"$n"
}
# a container's own setting for the updater (mowbite.update.<key>)
own() { docker container inspect -f "{{index .Config.Labels \"$L.$2\"}}" "$1" 2>/dev/null; }
# (container inspect: docker inspect takes an image of that name when the container is gone, as the planner's :latest)
exists() { docker container inspect "$1" > /dev/null 2>&1; }

# itself: by its name in compose.yaml, else by its id as its own mounts show it (on the host's network its hostname is the
# host's)
ME=${UPDATER_CONTAINER:-mowbite-updater}
# the helper of its own update (a test next to a real updater on the same docker: another name)
SELF=${UPDATER_SELF:-mowbite-updater-self}
# (its interface, asked every few seconds while its page is open, takes the folder it noted at its start: no docker)
if [ -n "$REQUEST_METHOD" ] && [ -z "$STATE_DIR" ] && [ -s /tmp/updater-state ]; then
  read -r STATE < /tmp/updater-state
else
  # (found by its id: then by its name, which stays when compose makes it anew)
  exists "$ME" || ME=$(docker container inspect -f '{{.Name}}' "$(sed -n 's|.*/containers/\([0-9a-f]\{64\}\)/.*|\1|p' /proc/self/mountinfo 2>/dev/null | head -n1)" 2>/dev/null | sed 's|^/||')
  STATE=${STATE_DIR:-$(label "$ME" project.working_dir)/.updater}
fi
CONF=$STATE/conf
STATUS=$STATE/status
# the OS's models that fit this mower and their pictures (os_models_look)
OS_MODELS=$STATE/os.models
LOG=$STATE/log
REQ=$STATE/request
# the data kept before updates, on the mower only (mower_params.yaml has the ntrip login)
DATA=$STATE/data
# seconds an emergency on MowBite OS stands unbroken before the way back may go anyway: it can't be reset there
OS_STUCK=600

now() { date +%s; }
up() { cut -d. -f1 /proc/uptime; }
log() {
  local tmp
  echo "$(date '+%F %T') $*" >> "$LOG"
  # a few hundred lines, nothing may grow
  if [ "$(wc -l < "$LOG")" -gt 400 ] && tmp=$(mktemp "$LOG.XXXXXX"); then
    if tail -n 300 "$LOG" > "$tmp"; then mv "$tmp" "$LOG"; else rm -f "$tmp"; fi
  fi
  # (callers chain on it: a log line never fails)
  return 0
}
# one line per value, the page gets them. no value: the key goes. written whole and moved in place, only when all of it
# got written (a full disk leaves the one there was)
status() {
  local key="$1"
  shift
  [ -f "$STATUS" ] || : > "$STATUS"
  # (one writer at a time: the updater, its own update's helper, the interface. without a lock file as it is)
  if { : >> "$STATUS.lock"; } 2> /dev/null; then
    { flock 7; status_set "$key" "$@"; } 7>> "$STATUS.lock"
  else
    status_set "$key" "$@"
  fi || return 1
  # (the notes a stop halfway goes on from: on the disk before the step they're for)
  case $key in pending_* | changed_* | stopping | removing | gone_* | *_failed | nokeep_openmower | nokeep_fw | openmower_fw_put | switch_os | os_drop | openmower_missing) sync "$STATUS" "${STATUS%/*}" ;; esac
}
status_set() {
  local key="$1" tmp
  shift
  tmp=$(mktemp "$STATUS.XXXXXX") || return 1
  # (sed, not grep: busybox's grep doesn't say when it couldn't write)
  if sed "/^$key /d" "$STATUS" > "$tmp" 2> /dev/null && { [ $# -eq 0 ] || echo "$key $*" >> "$tmp"; } 2> /dev/null; then mv "$tmp" "$STATUS"; else rm -f "$tmp"; return 1; fi
}
get() { sed -n "s/^$1 //p" "$STATUS" 2>/dev/null | head -n1; }

# a container's stack the way dockge runs it: its project, folder, compose files and env files, as its labels say or as
# noted (gone_of)
stack_of() {
  local l
  # (docker says an empty line for one that isn't there)
  l=$(docker container inspect -f "$COMPOSE_LABELS" "$1" 2>/dev/null) || l=$(gone_of "$1" | cut -d' ' -f4)
  echo "$l"
}
# compose in a container's stack, within $1 seconds: all its compose files and env files, from its folder
compose() {
  local t="$1" c="$2"
  shift 2
  compose_in "$t" "$(stack_of "$c")" "$@"
}
# (in the stack $2, as stack_of said it)
compose_in() {
  local t="$1" l="$2" project dir files envs
  shift 2
  project=${l%%|*}
  l=${l#*|}
  dir=${l%%|*}
  l=${l#*|}
  files=${l%%|*}
  envs=${l#*|}
  # (paths with spaces don't happen in dockge's stacks)
  files=$(printf '%s' "$files" | tr ',' '\n' | sed '/./!d; s/^/-f /')
  envs=$(printf '%s\n' "$envs" | tr ',' '\n' | sed '/./!d' | while read -r f; do
    case $f in /*) ;; *) f=$dir/$f ;; esac
    # (one it can't see left out: compose reads the folder's .env then)
    [ -f "$f" ] && echo "--env-file $f"
  done)
  # shellcheck disable=SC2086
  timeout "$t" docker compose -p "$project" --project-directory "$dir" $envs $files "$@"
}
in_compose() { [ -n "$(label "$1" project)" ] && [ -f "$(label "$1" project.config_files | cut -d, -f1)" ]; }
service() { label "$1" service; }

# a value as it was set, or the default. the file is only ever written by conf_put, the cgi checks what goes in
conf() {
  v=$(sed -n "s/^$1 //p" "$CONF" 2>/dev/null | head -n1)
  echo "${v:-$2}"
}
# (one of more lines is none: grep looks at each line by itself)
valid() {
  case $1 in *"
"*) return 1 ;; esac
  printf '%s' "$1" | grep -Eq "^($2)\$"
}
TAG='[A-Za-z0-9][A-Za-z0-9._-]{0,63}'
# a release's version: 1.2.0, 1.2.0-beta.1
VERSION_RE='[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}(-[0-9A-Za-z.]{1,32})?'
ID='[a-z][a-z0-9_]{0,40}'

# what a calibration may write into OpenMower's mower_params.yaml: its name for apps, the path of its keys, the unit
# and fixed bounds (not relative to the values before: the first calibration may be far off, and anyone on the network
# can ask). nothing else is ever written
CALIB='ticks_per_m ll/services/diff_drive/ticks_per_m ticks/m 100 10000
wheel_distance_m ll/services/diff_drive/wheel_distance_m m 0.15 0.80
antenna_offset_x xbot_positioning/antenna_offset_x m -0.60 0.60
antenna_offset_y xbot_positioning/antenna_offset_y m -0.30 0.30'
# lines "<path> <value>" of a request: each a path of the list, once, and a plain number within its bounds (none with a
# zero in front, yaml reads that as octal or a text, at most six digits before and after the point). the pairs on one
# line, 1 when one isn't like that or there's none
calib_valid() {
  awk -v list="$CALIB" '
    BEGIN { n = split(list, l, "\n"); for (i = 1; i <= n; i++) { split(l[i], f, " "); lo[f[2]] = f[4]; hi[f[2]] = f[5] } }
    NF == 0 { next }
    NF != 2 || !($1 in lo) || ($1 in seen) || $2 !~ /^-?(0|[1-9][0-9]{0,5})(\.[0-9]{1,6})?$/ || $2 + 0 < lo[$1] + 0 || $2 + 0 > hi[$1] + 0 { bad = 1; exit }
    { seen[$1] = 1; out = out (out == "" ? "" : " ") $1 " " $2 }
    END { if (bad || out == "") exit 1; print out }
  '
}
# what may be set of OpenMower's sounds (1.5.0 on, not in its legacy mode) in mower_params.yaml: its name for apps, its
# key in the sound block (calib.sh knows where that is) and the values it takes. a language is the code of one of the
# sounds_<code>.yaml in SOUNDS in OpenMower's container, written as that file's path
SOUND='enabled enabled true|false
volume volume -1|[0-9]|[1-9][0-9]|100
language config_file [a-z]{2,3}(_[A-Z]{2})?'
SOUNDS=/opt/open_mower_ros/src/open_mower/params
SOUND_BLOCK=ll/services/sound
# lines "<name> <value>" of a request: each a name of the list, once, with a value it takes, a language only one of $1
# (the codes offered). the pairs on one line, 1 when one isn't like that or there's none
sound_valid() {
  awk -v list="$SOUND" -v langs=" $1 " '
    BEGIN { n = split(list, l, "\n"); for (i = 1; i <= n; i++) { split(l[i], f, " "); re[f[1]] = "^(" f[3] ")$" } }
    NF == 0 { next }
    NF != 2 || !($1 in re) || ($1 in seen) || $2 !~ re[$1] || ($1 == "language" && !index(langs, " " $2 " ")) { bad = 1; exit }
    { seen[$1] = 1; out = out (out == "" ? "" : " ") $1 " " $2 }
    END { if (bad || out == "") exit 1; print out }
  '
}
# the block of OpenMower's automatic_mode in mower_params.yaml and its values: manual, semi-automatic, automatic
MODE_BLOCK=mower_logic
MODES='[0-2]'
# a request for it, the one line "automatic_mode <value>": as it is, 1 when it isn't like that
mode_valid() {
  local l
  l=$(cat)
  valid "$l" "automatic_mode $MODES" && echo "$l"
}

# the repository of an image reference (its tag or digest off)
repo_of() { printf '%s' "$1" | sed 's/@.*//; s/:[^:/]*$//'; }
digests() { docker image inspect -f '{{join .RepoDigests " "}}' "$1" 2>/dev/null; }
# all the digests it came with from repository $2 (one pushed under more tags has more), in one line
digests_in() { digests "$1" | tr ' ' '\n' | awk -F@ -v r="$2" '$1 == r {printf "%s%s", s, $2; s = " "}'; }

# the parts it looks after, as found at the last look (status "parts"): "<id>:<container>:<kind>" each
#   openmower  OpenMower: its image tag is VERSION in its stack's .env (edge, latest or its own)
#   image      a container from a registry: its tag pulled again, or the newest release (mowbite.update.stable)
#   build      a container built from a github context: built again when that moved or its base image changed
part_line() { get parts | tr ' ' '\n' | grep "^$1:"; }
box() { part_line "$1" | cut -d: -f2; }
# the part that runs as container $1, of kind $2 (none: any). the build part that does
part_of() { get parts | tr ' ' '\n' | awk -F: -v c="$1" -v k="${2:-}" '$2 == c && (k == "" || $3 == k) {print $1; exit}'; }
build_of() { part_of "$1" build; }
kind() { part_line "$1" | cut -d: -f3; }
part_ids() { get parts | tr ' ' '\n' | cut -d: -f1 | grep .; }

# OpenMower's version as its .env says, the channel it's on when nothing else is set. read the way compose reads it:
# VERSION=edge, "edge", 'edge', with export in front or a comment after, windows line ends
om_env() { echo "$(label "$OM" project.working_dir)/.env"; }
om_env_val() {
  { tr -d '\r' < "$(om_env)"; } 2>/dev/null | sed -n "s/^[[:space:]]*\(export[[:space:]][[:space:]]*\)\{0,1\}$1=//p" | head -n1 |
    sed 's/[[:space:]][[:space:]]*#.*//; s/^["'\'']//; s/["'\''][[:space:]]*$//; s/[[:space:]]*$//'
}
om_version() {
  v=$(om_env_val VERSION)
  valid "$v" "$TAG" && echo "$v"
}

# the channels: a part with releases beta or stable (the planner stable while none is set, its betas only for those who
# pick beta; the others beta), OpenMower edge, latest (its release) or what its .env has. automatic: 1 or 0 each
channel() {
  local d=beta
  [ "$1" = planner ] && d=stable
  [ "$(conf "$1" $d)" = stable ] && echo stable || echo beta
}
# (its interface takes the version of the .env as the updater noted it at its last look, the updater reads the file)
om_env_version() { if [ -n "$REQUEST_METHOD" ] && [ -n "$(get openmower_env)" ]; then get openmower_env; else om_version; fi; }
# ($1: the version of its .env as read before, not read again)
om_choices() { printf 'edge latest %s' "${1-$(om_env_version)}"; }
om_channel() {
  local e
  e=${1-$(om_env_version)}
  v=$(conf openmower "")
  case " $(om_choices "$e") " in *" $v "*) [ -n "$v" ] && echo "$v" && return ;; esac
  echo "${e:-edge}"
}
auto() { [ "$(conf "$1_auto" 0)" = 1 ]; }
# whether the mower is counted, and what goes when it isn't
count_on() { [ "$(conf count 1)" = 1 ]; }
uncount() { rm -f "$STATE/count_id" "$STATE/count_day"; }
# one change of the settings at a time: the next one waits and reads what this one wrote
conf_lock() {
  exec 9> "$STATE/conf.lock"
  timeout 5 flock 9
}
# $1 as all of the settings, written in one go: a full disk leaves the ones there were. not counted: its id gone right away
conf_put() {
  local tmp
  tmp=$(mktemp "$CONF.XXXXXX") || return 1
  if { [ -z "$1" ] || printf '%s\n' "$1"; } > "$tmp" && mv "$tmp" "$CONF"; then
    count_on || uncount
  else
    rm -f "$tmp"
    return 1
  fi
}
# count 0, the other settings as they are (a subshell: the updater's own lock is on 9 too)
count_off() (
  conf_lock || exit 1
  out=$(
    if [ -f "$CONF" ]; then sed '/^count /d' "$CONF" || exit 1; fi
    echo "count 0"
  ) || exit 1
  conf_put "$out"
)
# the number of a new data copy or rollback tag: after the newest there ($1), also when the clock went back
stamp() {
  local t
  t=$(now)
  case $1 in '' | *[!0-9]*) ;; *) [ "$1" -lt "$t" ] || t=$(($1 + 1)) ;; esac
  echo "$t"
}
# the folders of the data kept, of part $1 or of all, newest first. $2: only those kept before an update (update) or
# before data was put back (put)
data_dirs() {
  local d
  printf '%s\n' "$DATA"/*-* | grep -E "/${1:-$ID}-[0-9]+\$" | awk -F- '{print $NF, $0}' | sort -nr |
    cut -d' ' -f2- | while IFS= read -r d; do
      [ -z "$2" ] || [ "$(cat "$d/why" 2> /dev/null)" = "$2" ] && echo "$d"
    done
}

# a log as it may be shown: the given values out, the access in a url (user:password@) and what follows password,
# token, secret, a username or an api key with : or =, each as ***
redact() {
  # (through the environment: awk -v would read a backslash in one as an escape)
  SECRETS="$1" awk '
    function ci(w,   r, i, c, u, l) { r = ""; for (i = 1; i <= length(w); i++) { c = substr(w, i, 1); u = toupper(c); l = tolower(c); r = r (u != l ? "[" u l "]" : c) } return r }
    function lit(line, x,   out, p) { out = ""; while ((p = index(line, x)) > 0) { out = out substr(line, 1, p - 1) "***"; line = substr(line, p + length(x)) } return out line }
    BEGIN {
      n = split(ENVIRON["SECRETS"], s, "\n")
      # (up to the last @ before the host: a password can hold one)
      url = "://[^/@ :\"\047]+:[^ /\"\047]*@"
      kv = "(" ci("password") "|" ci("passwd") "|" ci("pwd") "|" ci("secret") "|" ci("token") "|" ci("username") "|" ci("api_key") "|" ci("apikey") ")[\"\047]?[ \t]*[:=][ \t]*[\"\047]?"
      val = "^[^\"\047 ,;}&]+"
    }
    {
      line = substr($0, 1, 1000)
      for (i = 1; i <= n; i++) if (length(s[i]) >= 3) line = lit(line, s[i])
      out = ""
      while (match(line, url)) { out = out substr(line, 1, RSTART + 2) "***:***@"; line = substr(line, RSTART + RLENGTH) }
      line = out line
      out = ""
      while (match(line, kv)) {
        head = substr(line, 1, RSTART + RLENGTH - 1)
        q = substr(head, length(head), 1)
        out = out head
        line = substr(line, RSTART + RLENGTH)
        # (in quotes: up to the closing one, spaces too)
        if (q == "\"" || q == "\047") { if (match(line, "^[^" q "]*")) line = "***" substr(line, RLENGTH + 1) }
        else if (match(line, val)) line = "***" substr(line, RLENGTH + 1)
      }
      print out line
    }'
}
