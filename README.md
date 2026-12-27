<p align="center">
  <img src="docs/logo.svg" alt="MowBite logo" width="96">
</p>

<h1 align="center">MowBite Updater</h1>

<p align="center">
  Keeps OpenMower, MowBite, the MowBite Planner and your other apps on the mower up to date.<br>
  Only while the mower is idle in its dock, and with a way back if a new version doesn't work.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/status-beta-d4ac4a" alt="Status: beta">
  <img src="https://img.shields.io/badge/Docker-Compose-5b9df0" alt="Docker Compose">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-4cbf72" alt="License: AGPL-3.0"></a>
  <a href="https://discord.gg/VpPFRx9Ce4"><img src="https://img.shields.io/badge/Discord-MowBite-5865f2?logo=discord&logoColor=white" alt="MowBite Discord"></a>
</p>

<p align="center">
  <a href="#get-started"><b>Get started</b></a> ·
  <a href="#how-an-update-goes"><b>How an update goes</b></a> ·
  <a href="#add-another-app"><b>Add another app</b></a> ·
  <a href="https://discord.gg/VpPFRx9Ce4"><b>Discord</b></a>
</p>

<p align="center">
  <a href="https://youtu.be/nUGaw1tlYOk"><img src="docs/video.webp" width="640" alt="MowBite in 83 seconds (YouTube)"></a><br>
  <sub>MowBite in 83 seconds, on YouTube</sub>
</p>

MowBite Updater runs as a container on an [OpenMower](https://github.com/ClemensElflein/open_mower_ros) mower, next to
OpenMower itself. It looks for new versions of the apps there, updates them on your tap or at night and checks that the
new version really works. If it doesn't, the version before comes back by itself.

You use it on its own page on the mower or in the [MowBite app](https://github.com/mkaaaaaay/mowbite) under Settings,
Updates. It comes with MowBite, and it also runs on its own in [Dockge](https://github.com/louislam/dockge).

> [!NOTE]
> **Beta.** MowBite Updater is at an early stage and things still change.

MowBite Updater is a community project and not affiliated with YardForce. Questions, test reports and news:
the [MowBite Discord](https://discord.gg/VpPFRx9Ce4).

## Contents

- [What it does](#what-it-does)
- [Get started](#get-started)
- [Use it](#use-it)
- [How an update goes](#how-an-update-goes)
- [Add another app](#add-another-app)
- [Good to know](#good-to-know)
- [The MowBite project](#the-mowbite-project)
- [License](#license)

## What it does

| | |
| --- | --- |
| **Updates** | OpenMower, MowBite, the MowBite Planner and any other app you add. Each card shows the version that runs and whether a new one is out. |
| **Only at rest** | Only while the mower is idle in its dock. It stops if the mower drives off, and holds MowBite's schedule while it restarts OpenMower or the planner. |
| **Your choice** | Your tap, or by itself at night on the days you pick. Out of the box, nothing updates by itself. |
| **Way back** | A new version that doesn't work goes back to the one before by itself. You can also go back with a tap. |
| **Data kept** | Before each update a copy of OpenMower's map and `mower_params.yaml` and of MowBite's settings and logs, the newest two. |
| **Room** | Checks there's enough free space first and cleans up old versions afterwards. |
| **Calibration, sounds and mode** | Writes a calibration, OpenMower's sound settings and its mode from MowBite into `mower_params.yaml`, and keeps the file from before. |
| **Itself** | Keeps itself up to date too, first. If its new version doesn't answer, the one before starts again. |
| **MowBite OS** | **In progress:** the switch from OpenMower to [MowBite OS](https://github.com/mkaaaaaay/mowbite-os) and back. There is no release of MowBite OS for an OpenMower mower yet. |

## Get started

1. **Install.** With MowBite there's nothing to do, it's part of MowBite's `compose.yaml`. Without MowBite, in Dockge
   on the mower (OpenMowerOS has it on port 5001): tap "+ Compose", name the stack `mowbite-updater`, paste the
   content of [compose.yaml](compose.yaml) and tap "Deploy".
2. **Open it.** On `http://<your-mower>:8083`, or in MowBite under Settings, Updates.
3. **Update.** Tap "Update" on an app's card, or switch on "Automatically at night" for it.

A stack of its own and the updater in MowBite's `compose.yaml` can't run at the same time, both are named
`mowbite-updater`. Installing MowBite later: remove this stack first, or leave the `updater:` block out of MowBite's
`compose.yaml`. (Its settings are in this stack's `.updater` folder, the one in MowBite's stack starts with its own.)

<details>
<summary><b>Or in a terminal on the mower</b></summary>

```bash
mkdir -p /opt/stacks/mowbite-updater && cd /opt/stacks/mowbite-updater
curl -O https://raw.githubusercontent.com/mkaaaaaay/mowbite-updater/main/compose.yaml
docker compose up -d
```

</details>

## Use it

| | |
| --- | --- |
| **Update** | Updates that app now, with the newest version even if the page doesn't show it yet. |
| **Automatically at night** | Lets it update that app by itself, at the time and on the days you pick. |
| **Back to the version before** | If something is wrong after an update: MowBite and other apps, and OpenMower as long as its registry still has the version before. |
| **Data kept** | The copies of data from before an update. Tap one to put it back: it keeps what is there now first, then puts the copy back and starts the app again, only with the mower idle in its dock. |
| **Make room** | Shows old versions and leftovers you can delete. After each update it clears leftovers without a name, the unused build cache and older versions beyond the ones it keeps by itself. |
| **MowBite Updater** | Its own card: "Update" there updates the updater itself. |

Its page looks like MowBite, in the design picked in MowBite when you open it from there. MowBite shows this page under
Settings, Updates, so whatever a newer updater can do shows up there without a new MowBite.

An app it knows but can't reach (its stack in another folder, or not started from a compose file) is listed with the
line that gives it the folder.

## How an update goes

![Check, update, prepare, switch, verify](docs/updates.svg)

- **Check.** It looks every 6 hours, "Check for updates" looks right away. A progress bar shows what it does from the
  moment you tap: while it gets ready, downloads and restarts an app, and while it checks for updates.
- **Only in the dock.** A tap while the mower is out isn't done and its card says so. At night it tries again every 10
  minutes. It stops if the mower drives off.
- **MowBite's schedule.** It holds the schedule's starts while it restarts OpenMower or the planner, and leaves
  OpenMower as it is in the 30 minutes before the schedule starts the mower.
- **OpenMower's own pause.** By itself it doesn't restart OpenMower for an update while that is in automatic mode and
  paused, or set to wait after rain (rain_mode 2, the wait isn't known), nor while only its mower_params.yaml says
  automatic, nor when its settings can't be read: the mower could set off after the restart. It tries again the next
  night. When started manually, the page asks first, and "Restart anyway" proceeds. A calibration or sound settings
  still waiting for the dock are dropped then, sent again they're written.
- **Itself first.** It updates itself before the apps: with "Update" on its own card or "Update all", and at night
  before the automatic updates, also when the mower isn't in the dock (its own update doesn't touch the mower). Its
  newest version then updates the apps. If its new version doesn't come up and answer for 45 seconds, the one before
  starts again.
- **Data and going back.** If a new MowBite doesn't start and had changed the format of its data, it goes back to the
  version before with its data from before the update, and keeps the newer data. OpenMower's map and
  `mower_params.yaml` only go back when you tap it.
- **Stopped halfway** (power gone): at its next start it puts things back or finishes checking, and starts what it had
  stopped for a restart. Only if the power goes in the few seconds it swaps itself for its new version, it may not come
  back: then tap "Update" on its stack in Dockge.

<details>
<summary><b>OpenMower and the planner</b></summary>

- **Versions:** it switches between edge, release (`latest`) and the version in its `.env` and updates only the
  OpenMower container. The MowBite Planner needs OpenMower 1.5.0 or newer (`OM_PLANNER=external`), the page warns you
  for an older version. With `OM_PLANNER=external` it builds the planner on the new version first (and sets
  `OPENMOWER_VERSION` in the planner's `.env` to it), then restarts OpenMower and the planner right after it. If the
  planner can't be built, OpenMower stays as it is. If the new version doesn't run, both go back.
- **Without room for two versions:** its card then offers to delete the version that runs first (and what's built on it,
  like the planner) and download the new one, only when you tap it. If you picked another version, `OPENMOWER_VERSION`
  in the planner's `.env` is set to it too. Until it runs the mower can't mow. If the new one doesn't start, the old one
  comes from its registry again. A download that fails is tried again every 10 minutes, 6 times, and the card shows the
  command to do it by hand.
- **Firmware:** OpenMower and the firmware on the mower's board have to match. Before downloading a new version, the
  updater checks which firmware it needs. If yours isn't compatible, OpenMower stays unchanged, and its card offers to
  update both together. That only happens when you tap it, never at night, and only with the mower ready in the dock.
  Everything is downloaded first. Then OpenMower stops, the firmware is installed, and OpenMower starts again. If that
  doesn't work, the updater goes back to the previous version and installs the newest firmware that matches it. If there
  isn't room for two versions, the card offers to delete the running version first. Both firmware versions are
  downloaded before that, and the board only gets the new one once the new OpenMower is on the mower. Going back then
  needs internet, and the mower can't drive or mow until it's restored. If you built your firmware yourself, the updater
  can't restore it. Don't turn the mower off during the update. To update both yourself, put the mower in the dock and
  set `VERSION="latest"` in OpenMower's `.env`. Then run `openmower pull`, `openmower start`, and `openmower
  update-firmware`. If you use the MowBite Planner, also set `OPENMOWER_VERSION=latest` in its `.env` and rebuild it.
  Test the emergency stop before you mow. If the firmware can't be checked in advance and the new version doesn't work
  with yours, the updater goes back to the previous version and shows the reason.
- **OpenMowerOS 3:** there OpenMower updates with the system (`openmower update-os`). The updater leaves OpenMower alone
  and keeps the other apps up to date.
- **Apps built from GitHub** (like the MowBite Planner): built again when GitHub has something new. The planner follows
  its releases: stable unless you pick beta on its card, then its betas come first. A build that changes nothing
  doesn't restart the app.

</details>

## Add another app

On its page (or in MowBite): **Add an app**, pick it from the list of your stacks' apps and tap "Add". "Take out" on its
card removes it again.

Or give the app these lines in its compose file (under its service) and deploy it again:

```yaml
    labels:
      mowbite.update: "on"
```

It then shows up on the updater's page. Without a check it waits for Docker's own health check, or else half a minute
without a crash.

<details>
<summary><b>Optional labels</b></summary>

| Label | What it does |
| --- | --- |
| `mowbite.update.name: My app` | the name shown |
| `mowbite.update.check: ":8080/health"` | the address that answers when the app works (on the app, or a full url) |
| `mowbite.update.log: "Server started"` | or: a line that shows up in its log when it works |
| `mowbite.update.gate: none` | may update while the mower is out mowing |
| `mowbite.update.stable: github:owner/repo` | offers "stable": the newest release of that repo, as a tag of the same image named like the release without a leading v (release v1.2.3: `:1.2.3`) |

</details>

## Good to know

- **Calibration** from MowBite: the values go into `mower_params.yaml` with the mower idle in its dock (it waits up to
  30 minutes for that), then OpenMower starts again on them. Only the known values within their bounds. The file before
  is kept: "Back" puts it back the same way, and if OpenMower doesn't come up on new values the file goes back by itself.
- **Sounds** (OpenMower 1.5.0 or newer, not in its legacy mode): on, volume and language from MowBite go into
  `mower_params.yaml` the same way, the language only as one of the sound files OpenMower has. Its copy of the file
  before is kept apart from the calibration's, and a calibration's "Back" isn't taken once sounds were set after it.
- **Mode:** OpenMower takes its mode (manual, semi-automatic, automatic) from `mower_params.yaml` each time it starts.
  When you change it in MowBite it goes in there too, right away, also while the mower is out: OpenMower isn't
  restarted for it. Nothing is written while OpenMower is stopped or MowBite OS runs. Its copy of the file before is
  kept apart too, and a calibration's "Back" isn't taken once the mode was changed after it.
- **MowBite OS instead of OpenMower** (in progress, no release for an OpenMower mower yet): its card offers the switch
  once MowBite OS has a stable release for your mower and you picked your mower's model in MowBite (only the models
  that fit it) and it works with the firmware on your mower's board. The release comes from MowBite's signed list of
  releases, its image by its digest. With the mower idle in its dock it keeps OpenMower's data, stops its containers,
  starts MowBite OS and waits until it runs, else OpenMower comes back as it was. Its card says when the OS couldn't
  take over the map or some of the settings. The way back goes the same way and takes the OS's map along, except when
  that one has another reference point, no areas, or an area that isn't to be mowed and your OpenMower (before 1.5.0)
  would mow it: OpenMower keeps its own map then. Its schedule from before the switch is on again. When MowBite OS
  doesn't answer at all, the way back asks once more, with OpenMower's map from before.
- **Room for the one that doesn't run:** "Make room" also offers the image of the one that doesn't run right now, only
  while nothing of the switch goes on, and deletes it only with the mower idle in its dock. MowBite OS's image goes
  with its containers (its stack's files and data stay), the next switch downloads it again. OpenMower's image goes
  as when there's no room for both (and what's built on it, like the planner), only while its registry still has its
  version and GitHub answers for what's built on it: the way back downloads it again, only with room for it.
- **Counted:** once a day, when it checks for updates, it tells `count.mowbite.com` that one more mower runs it: a
  random id made on the mower (not from its hardware), "openmower", the model, its own version and channel, and
  MowBite's version when it runs on the mower. Nothing else, no map, no place, no login. The counter keeps no IP
  addresses, only the last report of each id with its day and the country it came from. Turn it off on its page, in
  MowBite's settings or with `count 0` (see the interface below), the id is deleted then. A new one waits 25 minutes
  first. On MowBite OS the OS counts itself, the updater doesn't. If counting is turned off on MowBite OS, it stays off
  when you switch back to OpenMower. If it's turned off in the updater, that setting is passed on to MowBite OS during
  the switch, but only a newer version of the OS will use it.
- **One updater per mower:** a second one on the same Docker waits until the first one is gone.
- **Your stacks folder:** it works on the stacks in `/opt/stacks` (Dockge's folder). If yours are somewhere else, change
  both sides of that line in `compose.yaml`.
- **Docker access:** like Dockge it needs `/var/run/docker.sock`. It changes your stacks only through their compose
  files, so Dockge shows the same.
- **Settings and log** stay in its own stack folder (`.updater`), the copies of data there too, only root can read
  them and they never leave the mower (`mower_params.yaml` has your NTRIP login).
- **Tested** before every new version, which only goes out when all tests pass: `test/run.sh` runs it against a
  made-up mower on the machine's own docker (update and back, a version that doesn't start, the mower leaving the dock,
  a stop halfway, a request while it checks, picked apps, stable, OpenMower and the planner built on it, data kept and
  put back, also with the disk full or a stop halfway, the night, no answer from the registry, making room, builds,
  itself first, a new version of itself that runs but doesn't answer).

<details>
<summary><b>Settings (environment)</b></summary>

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
<summary><b>For other apps: the interface</b></summary>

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
  `days daily` (or `days 1,3,5`, Monday is 1), `picked app1,app2` (or `picked none`), `count 0` (not counted, its id
  deleted) or `count 1` (the default). Lines left out stay as they are
- `POST ?now` (itself first, then all apps) or `?now=<app>`, `?self` (only itself), `?back=<app>`, `?data=<app>-<at>`
  (a copy of its data back), `?check`, `?room`, `?free=img:<id>`, `?free=cache`, `?free=all` (`status.freed` says how
  it went, with the MB free before and after). Its own state is in `status` as `updater_running`, `updater_available`
  and `updater`. What came of an app last is `status.<app>`, from when `status.<app>_at` (unix time), the mower's time
  zone `status.clock` (`+0100`)
- `POST ?nokeep=openmower`: OpenMower without a copy of the version that runs, only while `status.openmower_nokeep`
  offers it (`yes ...`). When the offer ends with two firmware versions, the board's firmware goes with it and only
  `?nokeep_both=openmower` is taken. `status.nokeep_fw` then says what the board has
- `POST ?both=openmower`: installs the new OpenMower version and the mainboard firmware it needs in one go, only while
  `status.openmower_both` is set
- `POST ?fw=openmower`: retries the firmware after a failed rollback, only while `status.openmower_fw_put` is set
- `POST ?switch=os`: MowBite OS in OpenMower's place, only while `status.os_switch` offers it (`yes`). `?switch=openmower`:
  back to OpenMower, while it runs MowBite OS (`?switch=anyway`: with an emergency stop that can't be reset there, or
  after `status.os` said `error silent`). It takes the newest stable release of the OS (`status.os_release`), the
  line `os os-<commit>` in `?conf` keeps to one, `os none`: off. The models of it that fit the mower are in
  `status.os_models`, the one picked goes in with `os_model <key>`. `GET ?models`: their names, texts and pictures as
  the release has them, `?models=<key>` the picture
- `POST ?calib` with lines `<path> <value>`: a calibration into `mower_params.yaml`, only the paths and bounds in
  `status.calib_paths`. `?calib=back`: the file before the last one back. `status.calib` says how it went
- `POST ?sound` with lines `enabled true|false`, `volume <-1 to 100>`, `language <code>`: OpenMower's sounds into
  `mower_params.yaml` the same way, while `status.sound_values` is there, a language of `status.sound_languages`.
  `status.sound` says how it went
- `POST ?mode` with the line `automatic_mode <0|1|2>`: OpenMower's mode for its next start into `mower_params.yaml`,
  also while the mower is out, without a restart. `status.mode` says how it went (`written`, `same` when it was there
  already, `refused` with why), `status.mode_value` what the file has: `0`, `1`, `2`, `none` without it, `other` for
  another value, `-` when the file can't be read
- `POST ?held`: whether a restart of OpenMower by hand would end its pause, then in `status.openmower_held` with the
  time: `none`, `paused`, `automatic` (only what it starts with says so, `mower_params.yaml` or in its legacy mode
  `mower_config.sh`) or `params` (can't be read). Asked for within half an hour after `none`, an update isn't done if
  it's paused meanwhile (`status.openmower` `error paused asked`). Without asking, `?now=openmower` ends a pause and
  `?now` leaves a paused OpenMower as it is, like at night (`error paused`). `status.held` is `1` on an updater that
  answers it, from its start on
- `POST ?containers`: the containers of your stacks into the GET's `containers` (name, stack, state, since, restarts,
  image). `POST ?logs=<name>`: that container's last lines with passwords and logins out, then `GET ?logs`.
  `POST ?restart=<name>`: a running one of that list started again (OpenMower only idle in its dock, never next to
  MowBite OS, never the updater itself), `status.restarted` says how it went

</details>

## The MowBite project

- [MowBite](https://github.com/mkaaaaaay/mowbite): the app on the mower, with live dashboard, map editor, recording
  areas by driving, schedule and history. Also on
  [Google Play](https://play.google.com/store/apps/details?id=io.github.mkaaaaaay.mowbite).
- [MowBite OS](https://github.com/mkaaaaaay/mowbite-os): the software that runs the mower: positioning, mowing,
  docking and updates.
- [MowBite OS installer](https://github.com/mkaaaaaay/airseekers-tron-installer): puts MowBite OS on an Airseekers Tron over
  USB and takes it back to the vendor system.
- [MowBite Planner](https://github.com/mkaaaaaay/mowbite-planner): the mowing planner, it keeps the whole mower away
  from edges and obstacles, not just its middle.
- [mowbite-releases](https://github.com/mkaaaaaay/mowbite-releases): the signed release files of MowBite OS.
- [MowBite for Home Assistant](https://github.com/mkaaaaaay/mowbite-ha): Home Assistant integration for mowers that
  run OpenMower or MowBite OS, with the MowBite card and map.
- [MowBite for the Airseekers Tron](https://mowbite.com/airseekers-tron/): the web page with links to MowBite OS, the
  installer, the releases and the Discord.
- [MowBite Discord](https://discord.gg/VpPFRx9Ce4): questions, test reports and news.

## License

Copyright 2026 mkay

[GNU Affero General Public License v3.0](https://www.gnu.org/licenses/agpl-3.0.html) (AGPL-3.0-only), see
[LICENSE](LICENSE). You may use, change and pass on MowBite Updater, also commercially, as long as what you pass on or
offer over a network stays under the same license with its source. For terms other than the AGPL a separate license
is available from the licensor, for contact see the profile of [mkaaaaaay](https://github.com/mkaaaaaay). With a
contribution you give the licensor the right to use it under any terms as well, commercial ones too, and you confirm
that you may do so. MowBite Updater comes without any warranty.
