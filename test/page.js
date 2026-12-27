// the page's own steps without a browser: www/app.js on a document of a few lines, the updater's answers made up. what
// it says when the updater turns it away (403 under a name it doesn't take, bad) instead of "doesn't answer", and a
// two-tap button that asks on the button itself while the page isn't built anew (something selected). what failed a
// line, 1 then. (static.sh runs it)
'use strict';
const fs = require('fs');
const path = require('path');
const vm = require('vm');

let fails = 0;
const bad = (m) => {
  console.log('page.js: ' + m);
  fails++;
};
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

class El {
  constructor(tag) {
    Object.assign(this, {tagName: tag.toUpperCase(), nodeType: 1, kids: [], attrs: {}, on: {}, className: '', dataset: {}});
    const names = () => this.className.split(' ').filter(Boolean);
    this.classList = {
      add: (c) => (this.className = [...new Set([...names(), c])].join(' ')),
      toggle: (c, on) => (this.className = [...names().filter((x) => x !== c), ...(on ? [c] : [])].join(' ')),
      contains: (c) => names().includes(c),
    };
  }
  append(...k) {
    this.kids.push(...k);
  }
  replaceChildren(...k) {
    this.kids = k;
  }
  setAttribute(k, v) {
    this.attrs[k] = v;
  }
  getAttribute(k) {
    return k in this.attrs ? this.attrs[k] : null;
  }
  addEventListener(ev, f) {
    (this.on[ev] = this.on[ev] || []).push(f);
  }
  get textContent() {
    return this.kids.map((k) => (typeof k === 'string' ? k : k.textContent)).join('');
  }
  set textContent(t) {
    this.kids = [String(t)];
  }
  contains(n) {
    return n === this || this.kids.some((k) => k instanceof El && k.contains(n));
  }
  querySelector() {
    return null;
  }
  querySelectorAll() {
    return [];
  }
  getBoundingClientRect() {
    return {height: 0};
  }
  focus() {}
  click() {
    for (const f of this.on.click || []) f({target: this});
  }
}

// (the updater's answer to the next requests: its status, or what it says to a post)
let answer = {status: 403, text: 'not from the home network'};
let selected = false;
const ids = {app: new El('main'), say: new El('p'), alert: new El('p')};
const document = {
  documentElement: new El('html'),
  body: new El('body'),
  hidden: false,
  activeElement: null,
  referrer: '',
  createElement: (t) => new El(t),
  getElementById: (id) => ids[id] || null,
  addEventListener() {},
  querySelector: () => null,
  querySelectorAll: () => [],
};
const ctx = {
  document,
  console,
  URL,
  URLSearchParams,
  setTimeout,
  clearTimeout,
  setInterval: () => 0,
  navigator: {language: 'en'},
  location: {search: '', origin: 'http://mower.example.org', hostname: 'mower.example.org', reload() {}},
  AbortSignal: {timeout: () => undefined},
  getSelection: () => (selected ? {isCollapsed: false, anchorNode: ids.app} : {isCollapsed: true, anchorNode: null}),
  fetch: async () => {
    if (!answer) throw new Error('no answer');
    const a = answer;
    return {ok: a.status === 200, status: a.status, text: async () => a.text};
  },
};
ctx.window = ctx.self = ctx.top = ctx.parent = ctx;
vm.createContext(ctx);
const run = (code) => vm.runInContext(code, ctx);
const STATUS = JSON.stringify({
  conf: {at: '03:00', days: 'daily', picked: 'none', os: '', os_model: ''},
  parts: [],
  requested: false,
  status: {started: '1 sha256:x', checked: '1'},
  room: {items: [], cache: 0},
  containers: [],
  data: [],
  log: [],
});

(async () => {
  run(fs.readFileSync(path.join(__dirname, '..', 'www', 'app.js'), 'utf8'));
  // under a name it doesn't take: said so, with the name, not that it doesn't answer
  await wait(50);
  let text = ids.app.textContent;
  if (!text.includes('mower.example.org') || !text.includes('MOWBITE_ORIGINS') || text.includes('does not answer')) bad('403 to its status: ' + text);
  // a request it turns away or turns down, and one without an answer
  answer = {status: 200, text: STATUS};
  await run('load()');
  if (!run('st')) bad("its status not taken: " + ids.app.textContent);
  const said = async (a) => {
    answer = a;
    run("ask('back=mowbite')");
    await wait(50);
    return String(run('failed'));
  };
  text = await said({status: 403, text: 'not from the home network'});
  if (!text.includes('mower.example.org')) bad('403 to a request: ' + text);
  text = await said({status: 200, text: 'bad'});
  if (!text.includes('turned that down')) bad('bad to a request: ' + text);
  text = await said(null);
  if (text !== 'The updater did not answer.') bad('no answer to a request: ' + text);
  answer = {status: 200, text: STATUS};
  await run('load()');
  run('failed = null');

  // two taps with something selected in the page: the first asks on the button itself, the second goes
  let went = 0;
  ctx.go = () => went++;
  selected = true;
  let b = run("twoTaps('test:1', 'Take out', 'Really take out?', go)");
  b.click();
  if (b.textContent !== 'Really take out?' || !b.classList.contains('danger')) bad('two taps: the first one not asked on the button: ' + b.textContent);
  b.click();
  if (went) bad('two taps: a double tap taken as a yes');
  await wait(650);
  b.click();
  if (went !== 1 || b.textContent !== 'Take out') bad('two taps: the second one after the question: went ' + went + ', ' + b.textContent);
  // (and none while it's busy with the one before, whatever the button shows)
  run('sure = null; asked = true');
  b = run("twoTaps('test:2', 'Take out', 'Really take out?', go)");
  b.click();
  await wait(650);
  b.click();
  if (went !== 1) bad('two taps: taken while busy');

  // make room: the part that doesn't run by its name, the room after it in its question, never with the rest, and the
  // room before and after the last delete
  const find = (e, key) => (e.attrs && e.attrs['data-key'] === key ? e : (e.kids || []).map((k) => k instanceof El && find(k, key)).find(Boolean));
  const room = JSON.parse(STATUS);
  room.status = {...room.status, disk_free: '1024', freed: 'img:bbbbbbbbbbbb done ' + Math.floor(Date.now() / 1000) + ' 1024 7168'};
  room.room.items = [
    {id: 'aaaaaaaaaaaa', bytes: 1073741824, refs: '-', kind: 'os'},
    {id: 'bbbbbbbbbbbb', bytes: 5368709120, refs: 'ghcr.io/x/open_mower_ros:1.5.0', kind: 'openmower'},
    {id: 'cccccccccccc', bytes: 1000000, refs: '-', kind: 'dangling'},
    {id: 'dddddddddddd', bytes: 2000000, refs: '-', kind: 'dangling'},
  ];
  answer = {status: 200, text: JSON.stringify(room)};
  run('sure = null; asked = false');
  await run('load()');
  const f = run('roomFold()');
  text = f.textContent;
  if (!text.includes('MowBite OS') || !text.includes('OpenMower (1.5.0)') || !text.includes('1.0 GB free before, 7.0 GB now')) bad('make room: ' + text);
  if (!text.includes('(3 MB)')) bad('make room: the part that does not run in all of it: ' + text);
  b = find(f, 'img:aaaaaaaaaaaa');
  b.click();
  if (b.textContent !== 'Really delete? About 2.0 GB free afterward.') bad('make room: the room after it not asked: ' + b.textContent);
  run('sure = null');
  // OpenMower not restarted by itself: paused on automatic, or not saying
  for (const [why, want] of [['paused', 'automatic mode and paused'], ['automatic', 'configuration is set to automatic'], ['params', "couldn't read whether"]]) {
    room.status.openmower = 'error ' + why;
    answer = {status: 200, text: JSON.stringify(room)};
    await run('load()');
    const r = run("result({id: 'openmower', kind: 'openmower'})");
    if (!r || r.level !== 'warn' || !r.text.includes(want)) bad('openmower ' + why + ': ' + JSON.stringify(r));
  }
  // what restarts OpenMower by hand: looked at first (held), asked for at once when it ends nothing, else a question on
  // the card it was tapped on. the rest goes as it is
  const posts = [];
  const plain = ctx.fetch;
  ctx.fetch = async (u, o) => (o && o.method === 'POST' ? (posts.push(u.split('?')[1]), {ok: true, status: 200, text: async () => (heldBad && u.endsWith('?held') ? 'bad' : 'ok')}) : plain());
  let heldBad = false;
  const omPart = [{id: 'openmower', kind: 'openmower', container: 'om'}, {id: 'mowbite', kind: 'image', container: 'mb'}];
  const says = async (held, avail = 'yes x') => {
    answer = {status: 200, text: JSON.stringify({...room, parts: omPart, status: {...room.status, openmower: '', openmower_available: avail, openmower_held: held}})};
    await run('load()');
  };
  for (const [query, where] of [['now=openmower', 'openmower'], ['now', 'overview'], ['back=openmower', 'openmower'], ['nokeep=openmower', 'openmower'], ['data=openmower-17', 'openmower'], ['restart=om', 'containers']]) {
    posts.length = 0;
    run('asked = false; before = null');
    await says('none 5');
    run(`ask('${query}')`);
    await wait(20);
    if (posts.join() !== 'held' || !run('busy()')) bad(query + ': not looked at first: ' + posts);
    await says('none 5');
    if (posts.join() !== 'held') bad(query + ': an answer from before taken: ' + posts);
    await says('none 6');
    await wait(20);
    if (posts.join() !== 'held,' + query) bad(query + ': nothing ended, not asked for: ' + posts);
    // (paused: the question, nothing before it, cancelled for good)
    for (const [why, want] of [['paused', 'automatic mode and paused'], ['automatic', 'configuration is set to automatic'], ['params', "Couldn't check whether"]]) {
      posts.length = 0;
      run('asked = false; before = null');
      run(`ask('${query}')`);
      await wait(20);
      await says(why + ' ' + Math.random());
      await wait(20);
      let q = run(`h('div', null, heldHere('${where}'))`);
      if (posts.join() !== 'held' || !q.textContent.includes(want)) bad(query + ', ' + why + ': ' + posts + ', ' + q.textContent);
      if (run("heldHere('elsewhere')")) bad(query + ': asked on another card');
      if (find(q, 'held:yes').textContent !== (query.startsWith('nokeep') ? 'Delete and update anyway' : 'Restart anyway')) bad(query + ': confirmed as ' + find(q, 'held:yes').textContent);
      // (the button it was tapped on gone meanwhile, the others that update OpenMower wait)
      const card = run(`h('div', null, partCard(PARTS()[0]), overview())`);
      if (!!find(card, 'now:openmower') !== (where !== 'openmower') || !!find(card, 'all') !== (where !== 'overview')) bad(query + ': its button next to the question');
      for (const b of ['now:openmower', 'all']) if (find(card, b) && find(card, b).getAttribute('disabled') === null) bad(query + ': ' + b + ' not waiting for the question');
      find(q, 'held:no').click();
      await wait(20);
      if (posts.join() !== 'held' || run('before')) bad(query + ': cancelled, but ' + posts);
      run(`ask('${query}')`);
      await wait(20);
      await says(why + ' ' + Math.random());
      q = run(`h('div', null, heldHere('${where}'))`);
      find(q, 'held:yes').click();
      await wait(20);
      if (posts.join() !== 'held,held,' + query) bad(query + ': confirmed, but ' + posts);
    }
  }
  // (under the offer with the board's firmware: only the question's own buttons, named after what goes)
  for (const [query, yes] of [['nokeep_both=openmower', 'Delete and update anyway'], ['both=openmower', 'Restart anyway']]) {
    run('asked = false; before = null');
    answer = {status: 200, text: JSON.stringify({...room, parts: omPart, status: {...room.status, openmower: 'nospace 5900 1730', openmower_available: 'firmware x', openmower_needs: 'sha256:n sha256:r yes',
      openmower_both: 'v1.6.1 v1.5.0', openmower_line: '1.5 1.6', openmower_nokeep: 'yes 201 - - r/om:v1.5.0 v1.6.1 v1.5.0', openmower_held: 'paused 1'}})};
    await run('load()');
    run(`before = {query: '${query}', said: '', at: Date.now(), why: 'paused'}`);
    const card = run('partCard(PARTS()[0])');
    if (find(card, 'both:openmower') || find(card, 'nokeep:openmower') || find(card, 'now:openmower')) bad(query + ': other buttons next to the question');
    if (!find(card, 'held:yes') || find(card, 'held:yes').textContent !== yes) bad(query + ': confirmed as ' + (find(card, 'held:yes') || {}).textContent);
  }
  // (an updater that doesn't know it, one that doesn't say: as one that can't be read)
  run('asked = false; before = null');
  posts.length = 0;
  heldBad = true;
  run("ask('now=openmower')");
  await wait(20);
  if (run('before && before.why') !== 'params') bad('held turned down: ' + run('JSON.stringify(before)'));
  heldBad = false;
  run("ask('now=openmower')");
  await wait(20);
  run('before.at -= 41000');
  await run('load()');
  if (run('before && before.why') !== 'params' || posts.includes('now=openmower')) bad('held not said: ' + posts);
  for (const query of ['now=mowbite', 'back=mowbite', 'restart=mb', 'data=mowbite-17', 'check', 'room']) {
    run('asked = false; before = null');
    posts.length = 0;
    run(`ask('${query}')`);
    await wait(20);
    if (posts.join() !== query) bad(query + ': ' + posts);
  }
  run('asked = false; before = null');
  await says('none 5', 'no x');
  posts.length = 0;
  run("ask('now')");
  await wait(20);
  if (posts.join() !== 'now') bad('all without OpenMower: ' + posts);
  run('asked = false; failed = null');
  // (tapped, and paused since then)
  for (const [why, want] of [['paused', 'since you tapped'], ['automatic', 'since you tapped'], ['params', "couldn't check whether"]]) {
    room.status.openmower = 'error ' + why + ' asked';
    answer = {status: 200, text: JSON.stringify(room)};
    await run('load()');
    const r = run("result({id: 'openmower', kind: 'openmower'})");
    if (!r || r.level !== 'warn' || !r.text.startsWith('not restarted') || !r.text.includes(want)) bad('openmower ' + why + ' asked: ' + JSON.stringify(r));
  }
  ctx.fetch = plain;
  // a new OpenMower for other firmware: said on its card once, without a button, not counted. one that fits: as before
  for (const [avail, state, needs, line, want] of [
    ['yes x', '', 'sha256:n sha256:r yes', '1.5 1.6', 'OpenMower 1.6 needs'],
    ['failed x', 'skipped_failed', 'sha256:n sha256:r yes', '- 1.6', 'OpenMower 1.6 needs'],
    ['yes x', 'error firmware', 'sha256:n sha256:r yes', '', 'OpenMower needs'],
    ['yes x', '', 'sha256:n sha256:r no', '1.5 1.6', ''],
    ['yes x', '', '', '', ''],
  ]) {
    answer = {status: 200, text: JSON.stringify({...room, parts: [{id: 'openmower', kind: 'openmower'}], status: {...room.status, openmower_available: avail, openmower: state, openmower_needs: needs, openmower_line: line}})};
    await run('load()');
    const om = "{id: 'openmower', kind: 'openmower'}";
    const card = run(`partCard(${om})`).textContent;
    const top = run('overview()').textContent;
    const said = /isn't compatible with the firmware/.test(card);
    if (said !== !!want || !card.includes(want) || card.includes('Firmware update needed') !== !!want || /undefined|\{v\}|  /.test(card)) bad('firmware (' + needs + '): ' + card);
    if (!!run(`actButton(${om})`) === !!want) bad('firmware (' + needs + '): its button ' + !want);
    if (want && run(`result(${om})`)) bad('firmware (' + state + '): said twice');
    if (/Update all/.test(top) === !!want || /Firmware update needed/.test(top) !== !!want) bad('firmware (' + needs + '): the top: ' + top);
  }
  // with the firmware for it known: both offered in one go, asked twice, and what it says then
  {
    const om = "{id: 'openmower', kind: 'openmower'}";
    const show = async (status) => {
      answer = {status: 200, text: JSON.stringify({...room, conf: {...room.conf, openmower: 'edge'}, parts: [{id: 'openmower', kind: 'openmower'}], status: {...room.status, openmower_available: 'yes x', openmower_needs: 'sha256:n sha256:r yes',
        openmower_line: '1.5 1.6', openmower_both: 'v1.6.1 v1.5.0', ...status}})};
      await run('load()');
      return run(`partCard(${om})`).textContent;
    };
    let card = await show({});
    if (!/needs firmware 1\.6\.1.*installs firmware 1\.5\.0/.test(card) || !card.includes('Update OpenMower and firmware') || /couldn't find it|undefined|\{/.test(card)) bad('both: not offered: ' + card);
    if (!card.includes('New1.6 with firmware 1.6.1') || !card.includes('Test the emergency stop before you mow again.')) bad('both: the offer: ' + card);
    if (card.includes('You start this update yourself')) bad('both: the night said without it on: ' + card);
    run('st.conf.openmower_auto = 1');
    if (!run(`partCard(${om})`).textContent.includes('You start this update yourself')) bad('both: not said that the night leaves it');
    card = await show({openmower_line: ''});
    if (!card.includes('Edge with firmware 1.6.1')) bad('both: the offer without its line: ' + card);
    // the emergency stop to test for three days after firmware went onto the board, not after any other update
    const heed = 'Test the emergency stop';
    const t = Math.floor(Date.now() / 1000);
    const done = {openmower_available: 'no x', openmower_needs: '', openmower_both: ''};
    for (const [status, want] of [[`updated ${t} latest v1.6.1`, true], [`updated ${t - 4 * 86400} latest v1.6.1`, false], [`updated ${t} latest`, false]]) {
      card = await show({openmower: status, ...done});
      if (!card.includes('updated to Release') || card.includes('with firmware 1.6.1') !== / v1/.test(status) || card.includes(heed) !== want || card.includes('Update OpenMower and firmware')) bad('both: once done (' + status + '): ' + card);
    }
    card = await show({openmower: 'rolled_back both', openmower_at: String(t), ...done});
    if (!card.includes(heed)) bad('both: back, nothing new: ' + card);
    card = await show({openmower: 'rolled_back both', openmower_at: String(Math.floor(Date.now() / 1000))});
    if (!/update of openmower didn't work/i.test(run('overview()').textContent)) bad('both: back, the top: ' + run('overview()').textContent);
    if (!card.includes('running again with matching firmware') || !card.includes('Update OpenMower and firmware') || card.split(heed).length !== 2 || card.includes('can install both together')) bad('both: back: ' + card);
    // without room for both versions: the one that runs deleted first, with the firmware when the offer says so
    const room4 = 'yes 201 planner r/om:edge,r/pl:edge -';
    card = await show({openmower: 'nospace 5900 1730', openmower_nokeep: room4 + ' v1.6.1 v1.5.0'});
    if (!card.includes('Delete the old version and update both') || !/board to 1\.6\.1.*/.test(card) || !card.includes('installs firmware 1.5.0. This needs internet') || card.split('Try again without deleting').length !== 2 || card.includes('Update OpenMower and firmware') || card.includes("There's no way back") || /undefined|\{/.test(card)) bad('both, no copy: the offer: ' + card);
    // (asked for under its own name with the firmware)
    run('const realAsk = ask; let sent = ""; ask = (q) => (sent = q)');
    for (const [fw, want] of [[' v1.6.1 v1.5.0', 'nokeep_both=openmower'], ['', 'nokeep=openmower']]) {
      await show({openmower: 'nospace 5900 1730', openmower_nokeep: room4 + fw, ...(fw ? {} : {openmower_needs: '', openmower_both: ''})});
      run("sent = ''; sure = 'nokeep:openmower'; sureAt = 0");
      find(run(`partCard(${om})`), 'nokeep:openmower').click();
      if (run('sent') !== want) bad('both, no copy: asked for as ' + run('sent') + ', not ' + want);
    }
    run('ask = realAsk; sure = null');
    card = await show({openmower: 'nospace 5900 1730', openmower_nokeep: 'no room 7000 6000'});
    if (!card.includes("isn't possible here: even then there isn't room enough")) bad('both, no copy: not possible: ' + card);
    card = await show({openmower: 'nospace 5900 1730', openmower_needs: '', openmower_both: '', openmower_nokeep: room4});
    if (!card.includes("There's no way back") || !/Delete the old version and update(?! both)/.test(card) || !card.includes('Try again without deleting')) bad('no copy: the offer without firmware: ' + card);
    card = await show({openmower: 'error fw_board', openmower_at: '1'});
    if (!card.includes("the mower's board couldn't be found")) bad('both, no copy: the board not found: ' + card);
    card = await show({openmower: 'error missing', nokeep_fw: 'none v1.6.1 v1.5.0', nokeep_openmower: 'back r/om:edge r/om@sha256:d r/om:edge -', openmower_missing: '0 1 back r/om:edge r/om@sha256:d r/om:edge /stk'});
    if (!card.includes('installs the matching firmware afterwards') || card.includes('no working firmware')) bad('both, no copy: missing: ' + card);
    if (run("stepsOf('openmower', 'firmware')").join() !== 'back,download,extract,firmware,restart,wait') bad('both, no copy: its steps back: ' + run("stepsOf('openmower', 'firmware')"));
    // no firmware on the board: what to do, nothing else offered, the top red for as long as it lasts
    card = await show({openmower: 'error fw', openmower_at: '1', openmower_fw_put: 'old v1.6.1 v1.5.0'});
    if (!card.includes('no working firmware') || !card.includes('--tag v1.5.0') || !card.includes('Install firmware again') || !card.includes('Firmware missing') || card.includes('Firmware update needed') || card.includes('Update OpenMower and firmware')) bad('both: no firmware: ' + card);
    if (!/^Firmware missing.*isn't responding/.test(run('overview()').textContent)) bad('both: no firmware, the top: ' + run('overview()').textContent);
    // its steps: the firmware between the build and the restart, on the way back after it
    await show({openmower_fw_put: 'new v1.6.1 v1.5.0', pending_openmower: 'x'});
    if (run("stepsOf('openmower', 'firmware')").join() !== 'prepare,download,extract,firmware,restart,wait') bad('both: its steps: ' + run("stepsOf('openmower', 'firmware')"));
    await show({openmower_fw_put: 'old v1.6.1 v1.5.0', pending_openmower: 'x'});
    if (run("stepsOf('openmower', 'firmware')").join() !== 'back,firmware,restart,wait') bad('both: its steps back: ' + run("stepsOf('openmower', 'firmware')"));
    if (run("partCard(" + om + ")").textContent.includes('no working firmware')) bad('both: no firmware said while it goes on');
  }
  // the way back to a version for other firmware: said, not as a failure
  answer = {status: 200, text: JSON.stringify({...room, status: {...room.status, openmower_available: 'yes x', openmower: 'error firmware back', openmower_needs: 'sha256:n sha256:r yes'}})};
  await run('load()');
  if ((run("result({id: 'openmower', kind: 'openmower'})") || {}).level !== 'warn') bad('firmware: its way back not said');
  // on MowBite OS: what it couldn't take over, before each way back that OpenMower's schedule is on again, back anyway
  // only with an emergency that stood long enough or an OS that doesn't answer
  const since = Math.floor(Date.now() / 1000) - 700;
  room.status.openmower = '';
  room.status.os_switch = 'on ' + since;
  room.status.os_ran = 'om:no:running';
  for (const [os, more, want, anyway] of [
    ['switched 1 import', {}, [], false],
    ['switched 1 import nomap', {}, ["OpenMower's map couldn't be imported"], false],
    ['switched 1 import part', {}, ['not all settings'], false],
    ['error silent', {}, ["isn't responding", 'with the blade stopped', 'its map from before'], true],
    ['error emergency ' + since, {os_emergency: since + ' 600'}, ["couldn't be reset for 11 min"], true],
    ['error stop', {switch_os: 'openmower stop map'}, ["couldn't be stopped"], false],
  ]) {
    answer = {status: 200, text: JSON.stringify({...room, status: {...room.status, os, os_at: String(since), ...more}})};
    await run('load()');
    const p = run('osPart()');
    text = p ? p.textContent : 'nothing';
    for (const w of [...want, 'its schedule from before the switch']) if (!text.includes(w)) bad('on MowBite OS (' + os + '), not said: ' + w + ': ' + text);
    if (!find(p, 'switch:openmower')) bad('on MowBite OS (' + os + '): no way back');
    if (!!find(p, 'switch:anyway') !== anyway) bad('on MowBite OS (' + os + '): back anyway ' + !anyway);
    if (os === 'switched 1 import' && /took over|imported/.test(text)) bad('on MowBite OS: said twice: ' + text);
  }
  // the count: its switch as it's set, off with a tap. not on MowBite OS, which counts itself
  for (const [status, count, want] of [
    [{}, 1, true],
    [{}, 0, false],
    [{count: 'os'}, 1, null],
    [{os_ran: 'om:no:running', os_switch: 'on 1'}, 1, null],
  ]) {
    answer = {status: 200, text: JSON.stringify({...room, conf: {...room.conf, count}, status: {...room.status, os_ran: '', os_switch: '', ...status}})};
    await run('load()');
    const c = run('countCard()');
    const box = c && find(c, 'count');
    if (want === null ? c : !box || !!box.checked !== want || !c.textContent.includes('the ID is deleted')) bad('the count ' + count + ' ' + JSON.stringify(status) + ': ' + (box ? box.checked : c));
    if (want) {
      let sent = '';
      const was = ctx.fetch;
      ctx.fetch = async (url, o) => {
        if (o && o.method === 'POST') sent = url + ' ' + o.body;
        return {ok: true, status: 200, text: async () => 'ok'};
      };
      box.on.change[0]({target: {checked: false}});
      await wait(50);
      ctx.fetch = was;
      if (!/conf count 0\n$/.test(sent)) bad('the count not turned off: ' + sent);
    }
  }
  // getting ready counted from the tap, whatever asked for it
  for (const [word, part] of [['now', 'openmower'], ['nokeep', 'openmower'], ['both', 'openmower'], ['nokeep_both', 'openmower'], ['fw', 'openmower'], ['self', 'updater']]) {
    const what = word === 'self' ? 'self' : word + ':' + part;
    answer = {status: 200, text: JSON.stringify({...room, status: {...room.status, os_ran: '', os_switch: '', taken: '100 ' + what, run_parts: ''}})};
    await run('load()');
    const p = run("fromTap({part: '" + part + "', step: 'prepare', since: 130})");
    if (p.since !== 100) bad('ready since ' + p.since + ' after ' + what);
  }
  // back on OpenMower with its own map: why
  for (const [why, want] of [['datum', 'reference point'], ['empty', 'has no areas'], ['unsafe', 'area mowed'], ['silent', 'its own map']]) {
    answer = {status: 200, text: JSON.stringify({...room, status: {...room.status, os: 'back 1 old ' + why, os_switch: 'no firmware', os_ran: ''}})};
    await run('load()');
    const r = run('osResult()');
    if (!r || !r.text.includes(want)) bad('back on OpenMower (' + why + '): ' + JSON.stringify(r));
  }
  process.exit(fails ? 1 : 0);
})().catch((e) => {
  console.log('page.js: ' + (e && e.stack ? e.stack : e));
  process.exit(1);
});
