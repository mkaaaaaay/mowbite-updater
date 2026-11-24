# MowBite Updater

Keeps the apps on your OpenMower up to date: **OpenMower**, **MowBite**, the **MowBite Planner** and any other
app you add.

It only updates while the mower is **idle in its dock**. If a new version doesn't work, it **goes back to the old one**
by itself.

## What it does

- Shows each app's version and whether a new one is out. It looks every 6 hours, "Check for updates" looks right away.
- Updates an app right away when you tap "Update", with the newest version even if the page doesn't show it yet. Or by
  itself at night, if you switch that on. Out of the box, nothing updates by itself.
- Only while the mower is idle in the dock: at night it tries again every 10 minutes, a tap while the mower is out
  isn't done and its card says so. It stops if the mower drives off.
- With MowBite's schedule: it holds the schedule's starts while it restarts OpenMower or the planner, and leaves
  OpenMower as it is in the 30 minutes before the schedule starts the mower.
- Checks that the new version really works. If not, it goes back to the old version.
- Checks there's enough free space first and cleans up old versions afterwards.
- Shows what it does from the moment you tap: a progress bar while it gets ready, downloads and restarts an app, and
  while it checks for updates.
- Keeps itself up to date too, first: "Update" on its own card or "Update all", and at night before the automatic
  updates, also when the mower isn't in the dock (its own update doesn't touch the mower). Its newest version then
  updates the apps. If its new version doesn't come up and answer for 45 seconds, the one before starts again.

## Install

**With MowBite:** nothing to do, it's part of MowBite's `compose.yaml`.

**Without MowBite**, in Dockge on the mower (OpenMowerOS has it on port 5001):

1. Tap "+ Compose" and name the stack `mowbite-updater`.
2. Paste the content of [compose.yaml](compose.yaml).
3. Tap "Deploy".

Then open `http://<your-mower>:8083`.

A stack of its own and the updater in MowBite's `compose.yaml` can't run at the same time, both are named
`mowbite-updater`. Installing MowBite later: remove this stack first, or leave the `updater:` block out of MowBite's
`compose.yaml`. (Its settings are in this stack's `.updater` folder, the one in MowBite's stack starts with its own.)

<details>
<summary>Or in a terminal on the mower</summary>

```bash
mkdir -p /opt/stacks/mowbite-updater && cd /opt/stacks/mowbite-updater
curl -O https://raw.githubusercontent.com/mkaaaaaay/mowbite-updater/main/compose.yaml
docker compose up -d
```

</details>

## Use it

On its page `http://<your-mower>:8083`, or in MowBite under Settings, Updates:

- **Update** updates that app now.
- **Automatically at night** lets it update that app by itself, at the time and on the days you pick.
- **Back to the version before** if something is wrong after an update (MowBite and other apps, and OpenMower as long
  as its registry still has the version before).
- **Data kept**: before each update it keeps a copy of OpenMower's map and `mower_params.yaml` and of MowBite's
  settings and logs on the mower, the newest two. Tap one to put it back: it keeps what is there now first, then puts
  the copy back and starts the app again, only with the mower idle in its dock.
- **Make room** shows old versions and leftovers you can delete. After each update it clears leftovers without a name,
  the unused build cache and older versions beyond the ones it keeps by itself.
- **MowBite Updater** has a card of its own: "Update" there updates the updater itself.

Its page looks like MowBite, in the design picked in MowBite when you open it from there. MowBite shows this page under
Settings, Updates, so whatever a newer updater can do shows up there without a new MowBite.

An app it knows but can't reach (its stack in another folder, or not started from a compose file) is listed with the line
that gives it the folder.

## Add another app

On its page (or in MowBite): **Add an app**, pick it from the list of your stacks' apps and tap "Add". "Take out" on its
card removes it again.

Or give the app these lines in its compose file (under its service) and deploy it again:

```yaml
    labels:
      mowbite.update: "on"
```

It then shows up on the updater's page. Optional labels:

| Label | What it does |
| --- | --- |
| `mowbite.update.name: My app` | the name shown |
| `mowbite.update.check: ":8080/health"` | the address that answers when the app works (on the app, or a full url) |
| `mowbite.update.log: "Server started"` | or: a line that shows up in its log when it works |
| `mowbite.update.gate: none` | may update while the mower is out mowing |
| `mowbite.update.stable: github:owner/repo` | offers "stable": the newest release of that repo, as a tag of the same image named like the release without a leading v (release v1.2.3: `:1.2.3`) |

Without a check it waits for Docker's own health check, or else half a minute without a crash.

## Good to know

- **OpenMower:** it switches between edge, release (`latest`) and the version in its `.env` and updates only the
  OpenMower container. The MowBite Planner needs OpenMower 1.5.0 or newer (`OM_PLANNER=external`), the page warns you
  for an older version. With `OM_PLANNER=external` it builds the planner on the new version first (and sets
  `OPENMOWER_VERSION` in the planner's `.env` to it), then restarts OpenMower and the planner right after it. If the
  planner can't be built, OpenMower stays as it is. If the new version doesn't run, both go back.
- **OpenMower without room for two versions:** its card then offers to delete the version that runs first (and what's
  built on it, like the planner) and download the new one, only when you tap it. Until it runs the mower can't mow.
  If the new one doesn't start, the old one comes from its registry again. A download that fails is tried again every
  10 minutes, 6 times, and the card shows the command to do it by hand.
- **OpenMower and its firmware:** a new OpenMower that keeps the motors off because the firmware is too old goes back
  to the version before by itself, its card says so. Run `openmower update-firmware`, then tap "Try again". Before an
  update to another version line (1.3 to 1.4) the card warns you.
- **Calibration** from MowBite: the values go into `mower_params.yaml` with the mower idle in its dock (it waits up to
  30 minutes for that), then OpenMower starts again on them. Only the known values within their bounds. The file before
  is kept: "Back" puts it back the same way, and if OpenMower doesn't come up on new values the file goes back by itself.
- **Sounds** (OpenMower 1.5.0 or newer, not in its legacy mode): on, volume and language from MowBite go into
  `mower_params.yaml` the same way, the language only as one of the sound files OpenMower has. Its copy of the file
  before is kept apart from the calibration's, and a calibration's "Back" isn't taken once sounds were set after it.
- **MowBite OS instead of OpenMower:** its card offers the switch once MowBite OS has a stable release for your mower
  and you picked your mower's model in MowBite (only the models that fit it). The release comes from MowBite's signed
  list of releases, its image by its digest. With the mower idle in its dock it keeps OpenMower's data, stops its
  containers, starts MowBite OS and waits until it runs, else OpenMower comes back as it was. The way back goes the
  same way and takes the OS's map along.
- **One updater per mower:** a second one on the same Docker waits until the first one is gone.
- **OpenMowerOS 3:** there OpenMower updates with the system (`openmower update-os`). The updater leaves OpenMower alone
  and keeps the other apps up to date.
- **Apps built from GitHub** (like the MowBite Planner): built again when GitHub has something new. The planner
  follows its releases: stable unless you pick beta on its card, then its betas come first. A build that changes
  nothing doesn't restart the app.
- **Your stacks folder:** it works on the stacks in `/opt/stacks` (Dockge's folder). If yours are somewhere else, change
  both sides of that line in `compose.yaml`.
- **Docker access:** like Dockge it needs `/var/run/docker.sock`. It changes your stacks only through their compose
  files, so Dockge shows the same.
- **Settings and log** stay in its own stack folder (`.updater`), the copies of data there too, only root can read
  them and they never leave the mower (`mower_params.yaml` has your NTRIP login).
- **Data and going back:** if a new MowBite doesn't start and had changed the format of its data, it goes back to the
  version before with its data from before the update, and keeps the newer data. OpenMower's map and
  `mower_params.yaml` only go back when you tap it.
- **Stopped halfway** (power gone): at its next start it puts things back or finishes checking. Only if the power goes
  in the few seconds it swaps itself for its new version, it may not come back: then tap "Update" on its stack in Dockge.
- **Tested** before every new version, which only goes out when all tests pass: `test/run.sh` runs it against a
  made-up mower on the machine's own docker (update and back, a version that doesn't start, the mower leaving the dock,
  a stop halfway, a request while it checks, picked apps, stable, OpenMower and the planner built on it, data kept and
  put back, also with the disk full or a stop halfway, the night, no answer from the registry, making room, builds,
  itself first, a new version of itself that runs but doesn't answer).

<details>
<summary>Settings (environment)</summary>

All optional, in `compose.yaml` under `environment`:

| | |
| --- | --- |
| `PORT` | its page, default `8083` |
| `MQTT_HOST`, `MQTT_PORT` | OpenMower's broker on the mower, default `127.0.0.1:1883` like OpenMower itself |
| `MQTT_USER`, `MQTT_PASSWORD` | if it needs a login |

MowBite's schedule is held on that broker and, while OpenMower sends to an external one too (`external_mqtt_*` in
`mower_params.yaml`), there with OpenMower's prefix.

</details>

<details>
<summary>For other apps: the interface</summary>

The same one its page and MowBite use, on port 8083. A `POST` needs the header `Content-Type: application/json`
(the body stays plain lines): so a web page some browser has open can't change anything directly, programs and its own
page can. Through MowBite (its `update` script) MowBite's rules apply: its page, the app and pages from your home
network.

- `GET /cgi-bin/updater`: settings, apps, status, what can go and the log as JSON. While it updates, `status.progress`
  says what it does: `<app> <step> <percent or -> <since> [<done> <of>]`, steps `prepare`, `download`, `extract`,
  `build`, `restart`, `wait`, `back`, `data`. `data` lists the copies of data kept (`part`, `at`, `why`: `update` or
  `put`, `what`), never their content. `requested` is true while a request waits for it, `status.taken`
  (`<since> now:<app> self back:<app> ...`) from when it takes one until its run shows, `status.looking` (`<since>`)
  while it looks for updates
- `POST /cgi-bin/updater?conf` with lines like `openmower edge`, `mowbite stable`, `mowbite_auto 1`, `at 03:00`,
  `days daily` (or `days 1,3,5`, Monday is 1), `picked app1,app2` (or `picked none`). Lines left out stay as they are
- `POST ?now` (itself first, then all apps) or `?now=<app>`, `?self` (only itself), `?back=<app>`, `?data=<app>-<at>`
  (a copy of its data back), `?check`, `?room`, `?free=img:<id>`, `?free=cache`, `?free=all`. Its own state is in `status` as `updater_running`, `updater_available`
  and `updater`. What came of an app last is `status.<app>`, from when `status.<app>_at` (unix time), the mower's time
  zone `status.clock` (`+0100`)
- `POST ?nokeep=openmower`: OpenMower without a copy of the version that runs, only while `status.openmower_nokeep`
  offers it (`yes ...`)
- `POST ?switch=os`: MowBite OS in OpenMower's place, only while `status.os_switch` offers it (`yes`). `?switch=openmower`:
  back to OpenMower, while it runs MowBite OS. It takes the newest stable release of the OS (`status.os_release`), the
  line `os os-<commit>` in `?conf` keeps to one, `os none`: off. The models of it that fit the mower are in
  `status.os_models`, the one picked goes in with `os_model <key>`. `GET ?models`: their names, texts and pictures as
  the release has them, `?models=<key>` the picture
- `POST ?calib` with lines `<path> <value>`: a calibration into `mower_params.yaml`, only the paths and bounds in
  `status.calib_paths`. `?calib=back`: the file before the last one back. `status.calib` says how it went
- `POST ?sound` with lines `enabled true|false`, `volume <-1 to 100>`, `language <code>`: OpenMower's sounds into
  `mower_params.yaml` the same way, while `status.sound_values` is there, a language of `status.sound_languages`.
  `status.sound` says how it went
- `POST ?containers`: the containers of your stacks into the GET's `containers` (name, stack, state, since, restarts,
  image). `POST ?logs=<name>`: that container's last lines with passwords and logins out, then `GET ?logs`.
  `POST ?restart=<name>`: a running one of that list started again (OpenMower only idle in its dock, never next to
  MowBite OS, never the updater itself), `status.restarted` says how it went

</details>

## License

GPL-3.0, see [LICENSE](LICENSE).
