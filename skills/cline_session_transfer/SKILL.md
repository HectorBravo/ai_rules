---
name: hector-cline_session_transfer
description: Move a Cline session between computers (laptop -> main PC, work -> home). Locate
  a session by title, zip it into the current folder, or ship it over ssh and register it on
  the other machine. Covers listing sessions (pinned + last N by last message), session
  details, packing with fork chain and sub-agents, and restoring folders PLUS the sessions.db
  index rows that make a transferred session actually appear in history. Use when the user
  wants to back up, transfer, hand over, move, restore or merge a Cline session.
---

No bundled script, deliberately. Work with the shell plus `node` primitives so this survives a
Cline format change: **read what is actually on disk first, then act on that.** The snippets
are verified starting points, not gospel.

`node` is the only dependency and it is guaranteed — Cline runs on it. Do **not** assume
`python3`, `jq` or the `sqlite3` CLI exist (the `sqlite3` CLI is absent on this machine).

### Running the snippets on each OS

Bash/zsh (Linux, macOS, Git Bash) run them as written. **PowerShell and cmd cannot** —
`node -e '<script>'` is bash quoting, and PowerShell mangles `$`, backticks and nested quotes.
On Windows, write the snippet to a `.js` file and run `node file.js` instead:

```powershell
# Windows: here-string to a file, then run it (no shell quoting involved)
@'
console.log(process.env.USERPROFILE)   // snippet body goes here
'@ | Set-Content -Encoding UTF8 snip.js
node snip.js
```

In those snippets, `process.env.HOME` is Linux/macOS; Windows reports `os.homedir()` — prefer
`os.homedir()` in anything you write fresh, since it is correct on all three.

SQLite string literals in these snippets **must use single quotes** — `"..."` is an identifier,
so `where session_id="x"` fails with `no such column`. Use `?` placeholders.

## 1. Verify before acting — Cline owns this format

Re-confirm these before a transfer. If one no longer holds, stop, inspect the real files and
adapt; never push a stale recipe through and call it done.

| Assumption | Check |
| --- | --- |
| Data dir `~/.cline/data` | `ls ~/.cline/data` |
| One folder per session, record named after it | each dir holds `<id>/<id>.json` |
| Sessions are indexed in SQLite | `node -e "const{DatabaseSync}=require('node:sqlite');const d=new DatabaseSync(process.env.HOME+'/.cline/data/db/sessions.db',{readOnly:true});console.log(d.prepare('select count(*) c from sessions').get())"` |
| `metadata.title` / `.pinned` / `.fork` exist | `node -e` over one `<id>.json` |
| `node:sqlite` works | `node --version` (needs >= 22.5; v24 here) |

## 2. Locations

| | Linux / macOS | Windows |
| --- | --- | --- |
| session folders | `~/.cline/data/sessions` | `%USERPROFILE%\.cline\data\sessions` |
| index db | `~/.cline/data/db/sessions.db` | `%USERPROFILE%\.cline\data\db\sessions.db` |
| full-text index | `~/.cline/data/db/session-search.db` | same, under `%USERPROFILE%` |

Resolve home as `os.homedir()` (node), `$HOME` (bash), `$env:USERPROFILE` (PowerShell). Never
hardcode it — it differs between machines, which is the whole problem being solved.

## 3. The data model

### 3.1 One folder per session
```
sessions/<session_id>/
    <session_id>.json              the record; file name == parent folder name
    <session_id>.messages.json     the transcript
    <session_id>.compaction.json   optional
    agent_<uuid>.messages.json     sub-agent transcripts, stored in the PARENT folder
sessions/<parent>__agent_<uuid>/   sub-agent sessions: separate sibling folders, each with its
                                   own record but its transcript in the parent folder
```
Two id schemes exist: `<epochMs>_<5 chars>` and the newer `session_<epochMs>_<5 chars>`.
Match both; never assume one.

### 3.2 The record (`<id>.json`)
| Field | Notes |
| --- | --- |
| `started_at` | ISO-8601 `Z`. **Not** reliably equal to the epoch inside the id (observed drift from seconds up to ~19 h). Never derive one from the other. |
| `ended_at` | Last message. **Absent while the session is open** → fall back to the mtime of `<id>.messages.json`, then `started_at`. |
| `model`, `provider` | What it ran on. |
| `cwd`, `workspace_root` | Machine-local; must be rewritten on the target (§6). |
| `messages_path`, `compaction_path` | Absolute paths into the session folder; must be rewritten. |
| `status`, `exit_code`, `pid`, `source`, `team_name` | Lifecycle. A foreign `pid` must not survive a restore — it can look like a live process. |
| `prompt` | First user prompt; also the title fallback. |

### 3.3 `metadata` — the keys that matter
| Key | Notes |
| --- | --- |
| `title` | The name the user gave it. Match case-insensitively and tolerate `Title`. **Titles are not unique** — forks frequently duplicate them. |
| `pinned` | Present and `true` when pinned; absent means unpinned. |
| `fork.forkedFromSessionId` | Parent session id. |
| `fork.forkedAt` | When the fork was made. |
| `fork.model`, `fork.provider` | Optional overrides; absent means "inherit the session's". |
| `git.url`, `git.branch` | Repository the session worked in. |

### 3.4 The index db — why copying a folder is not enough
Cline lists **and opens** sessions from SQLite, never from disk:

```sql
SELECT ... FROM sessions WHERE session_id = ?     -- no fallback to the folder
```

A copied folder stays invisible until a row exists. Columns: `session_id` (PK), `source`,
`pid`, `started_at`, `ended_at`, `exit_code`, `status`, `status_lock`, `interactive`,
`provider`, `model`, `cwd`, `workspace_root`, `team_name`, `enable_tools`, `enable_spawn`,
`enable_teams`, `parent_session_id`, `parent_agent_id`, `agent_id`, `conversation_id`,
`is_subagent`, `prompt`, `metadata_json`, `transcript_path`, `hook_path`, `messages_path`,
`updated_at`.

Several are **NOT NULL** without defaults (`hook_path`, `updated_at`, `source`, `pid`,
`started_at`, `status`, `interactive`, `provider`, `model`, `cwd`, `workspace_root`,
`enable_*`) — a hand-written partial INSERT **fails**. Always insert exactly the column set
carried by the archived row.

### 3.5 What does not transfer
- `session-search.db` (FTS5, often hundreds of MB): a restored session is **listed and fully
  openable but not full-text searchable** until Cline re-indexes. Tell the user.
- `session-search.db` (FTS5, often hundreds of MB): a restored session is **listed and fully
  openable but not full-text searchable** until Cline re-indexes. Tell the user.
- `checkpoint-scratch/` and git checkpoint refs: "restore file changes" from an old checkpoint
  will not resolve on the target. The conversation itself is unaffected.

## 4. Presenting sessions

Layout the user expects (do not improvise a different one):

```
  #  PIN  LAST MESSAGE      SESSION                       TITLE
  1       2026-12-11 11:11  session_1796971376782_i3nyt   I need your help to create a new..
  3       2026-12-10 18:17  1796904304394_6rgc1           MR86  [fork of 1796890895374_ki76k @ 2026-12-10 12:22]
```

- All **pinned** sessions plus the **N** most recent unpinned ones (default **10**), in one
  table **sorted purely by last message** — pinned are simply always included, never floated.
- `#` is the session's rank in the full by-last-message list, so a number means the same
  session whatever N printed the table; gaps are sessions outside the selection.
- `PIN` column: `yes` / blank.
- **Timestamps: 24-hour local, `%Y-%m-%d %H:%M`, no timezone suffix and no UTC offset** in the
  values. Pad the hour (`08:52`, never `8:52`) — `toLocaleString` does not pad and appends a
  `GMT+4` tail, so format the numbers by hand. State "24-hour local" once, in the header only.
- `SESSION`: the full id, unless it exceeds 40 characters, then `first5...last5`.
- Forks append to the title: `[fork of <source id> @ <when the source started>]`. Take that
  timestamp from the **source record's `started_at`**, never from its id; if the source is not
  on this machine, fall back to the id's epoch and mark it with `~`.

Selection (`<sel>`) — resolve in this order and **never guess**:
1. number → that rank; 2. exact session id (full or trimmed form); 3. exact title,
case-insensitive; 4. partial title; 5. partial id. If several match, print the candidates in
the same table and ask the user which one. Ambiguous titles are normal (forks duplicate them),
not an obstacle to route around.

### Listing snippet (verified)

```bash
node -e '
const fs=require("fs"),path=require("path");
const SD=process.env.CLINE_SESSIONS_DIR||path.join(process.env.HOME,".cline","data","sessions");
const N=(a=>a?+a:10)(process.argv.find((v,i)=>i>0&&/^\d+$/.test(v))), pad=n=>String(n).padStart(2,"0");
const fmt=d=>{const t=new Date(d);return `${t.getFullYear()}-${pad(t.getMonth()+1)}-${pad(t.getDate())} ${pad(t.getHours())}:${pad(t.getMinutes())}`};
const short=s=>s.length>40?s.slice(0,5)+"..."+s.slice(-5):s;
const recs=[];
for(const id of fs.readdirSync(SD)){
  const f=path.join(SD,id,id+".json"); if(!fs.existsSync(f))continue;
  try{const r=JSON.parse(fs.readFileSync(f,"utf8")); r.session_id=id; recs.push(r);}catch(e){}
}
const started=new Map(recs.map(r=>[r.session_id,r.started_at]));
const last=r=>{                                 // ended_at -> transcript mtime -> started_at
  if(r.ended_at)return new Date(r.ended_at).getTime();
  let best=0; try{for(const f of fs.readdirSync(path.join(SD,r.session_id)))
    if(f.endsWith(".messages.json"))best=Math.max(best,fs.statSync(path.join(SD,r.session_id,f)).mtimeMs);}catch(e){}
  return best||new Date(r.started_at||0).getTime();};
const title=r=>{
  let t=r.metadata?.title||r.metadata?.Title||(r.prompt||"").replace(/\s+/g," ").trim()||"(untitled)";
  t=t.length>32?t.slice(0,32).trimEnd()+"..":t;
  const src=r.metadata?.fork?.forkedFromSessionId;
  if(src){const st=started.get(src)||src.match(/(\d{13})/)?.[1];
    t+=`  [fork of ${short(src)}`+(st?` @ ${fmt(st)}${started.get(src)?"":"~"}`:"")+"]";}
  return t;};
recs.sort((a,b)=>last(b)-last(a));
const rank=new Map(recs.map((r,i)=>[r.session_id,i+1]));
const pin=recs.filter(r=>r.metadata?.pinned), unp=recs.filter(r=>!r.metadata?.pinned);
const rows=[...pin,...unp.slice(0,N)].sort((a,b)=>last(b)-last(a));
console.log(`Cline sessions - ${fmt(Date.now())} (24-hour local)   ${pin.length} pinned + ${Math.min(N,unp.length)} most recent unpinned`);
console.log("  #  PIN  LAST MESSAGE      SESSION                       TITLE");
for(const r of rows)console.log(`${String(rank.get(r.session_id)).padStart(3)}  ${(r.metadata?.pinned?"yes":"").padEnd(3)}  ${fmt(last(r))}  ${short(r.session_id).padEnd(28)}  ${title(r)}`);
' 10
```

For one session's details, print the record fields from §3.2/§3.3 plus the folder's file list
and size — that is what the user checks before approving a transfer.

## 5. Packing a session

Carry by default: the session, its **whole fork chain** (walk `fork.forkedFromSessionId`
upwards, guarding against cycles), and its `<id>__agent_*` sibling folders. A missing ancestor
is reported and skipped, not an error.

Capture what the target cannot derive — the index rows and the table DDL:

```bash
node -e '
const fs=require("fs"),path=require("path"),{DatabaseSync}=require("node:sqlite");
const home=process.env.HOME, SD=path.join(home,".cline","data","sessions");
const DB=path.join(home,".cline","data","db","sessions.db");
const rows=[], missing=[];
const ids=process.argv.slice(1).filter(a=>fs.existsSync(path.join(SD,a)));   // tolerate -e or file form
const d=new DatabaseSync(DB,{readOnly:true});
for(const id of ids){const r=d.prepare("select * from sessions where session_id=?").get(id);
  if(r)rows.push(r);else missing.push(id);}
const ddl=d.prepare("select sql from sqlite_master where type=? and name=?").get("table","sessions")?.sql??null;
d.close();
fs.writeFileSync("manifest.json",JSON.stringify({                    // written into the user's folder
  origin:{home,sessions_dir:SD,db:DB,packed:new Date().toISOString()},
  sessions:ids,db_rows:rows,sessions_table_ddl:ddl,rows_missing:missing},null,2));
console.log("captured",rows.length,"row(s); missing:",missing.join(",")||"none");
' <ids...>

# the manifest comes from the user's folder, the folders from the data dir: two invocations,
# because zip has no "cd" option (appending keeps the archive paths relative)
ARCH="$(pwd)/<slug>_<short-id>.cline-session.zip"
zip -q "$ARCH" manifest.json
( cd ~/.cline/data && zip -qr "$ARCH" sessions/<id1> sessions/<id2> )   # -r is required
chmod 600 "$ARCH" && rm -f manifest.json
unzip -l "$ARCH"                                                        # verify files, not just dirs
ls -lh "$ARCH"
```

The archive layout is `manifest.json` + `sessions/<id>/…`, and the manifest must never be left
inside `~/.cline/data/sessions` — that folder belongs to Cline. The restore step accepts either
that layout or the flatter `manifest.json` + `<id>/…` a Windows tool produces.

```powershell
# Windows: same archive contents (Compress-Archive is bundled)
$ids = '<id1>','<id2>'
$arch = Join-Path $PWD "<slug>_<short-id>.cline-session.zip"
Compress-Archive -Path manifest.json -DestinationPath $arch -CompressionLevel Optimal
foreach ($id in $ids) { Compress-Archive -Path "$env:USERPROFILE\.cline\data\sessions\$id" -DestinationPath $arch -Update }
Get-Item $arch | Select-Object Name,Length
```

`chmod 600` has no PowerShell equivalent; NTFS ACLs are inherited, so on Windows advise the user
to delete the archive once the transfer is confirmed.

Copying **whole folders** is the future-proofing: new files travel automatically. `chmod 600`
because these archives contain full transcripts, secrets included.

If a row cannot be captured (db locked/absent), say so — the target must then rebuild one, and
every NOT NULL column without a default has to be supplied by hand.

## 6. Restoring — this is what makes it seamless

Work through these in order; report each one.

1. **Unpack and read `manifest.json`** (origin paths, session ids, `db_rows`, DDL).
2. **Conflict check first, before writing**: the snippets **never overwrite** an existing target
   folder or db row — they report `SKIP (already on target)` and leave it alone. If the user
   wants a session replaced, delete that folder and row first, then re-run.
3. **Copy the whole folders** into the target sessions dir.
4. **Rewrite machine-local paths** in every `<id>.json`: longest prefix first
   (`origin.sessions_dir` → target sessions dir, then `origin.home` → target home, then any
   repo prefix the user supplies). Keys: `cwd`, `workspace_root`, `messages_path`,
   `compaction_path`, and `metadata.messagesPath` if present. Then **set `messages_path` /
   `compaction_path` to the files that actually landed** rather than trusting the mapping.
5. **Snapshot the live index db** with `VACUUM INTO` — WAL is on, so copying the `.db` file
   alone silently misses the newest rows.
6. **Insert the archived rows using exactly the columns the archive carries** (§3.4), skipping
   ids that already exist unless the user asked to replace them, and **reset `pid` to 0** (a
   foreign pid can look like a live process).
7. **Fresh target** (no db): create it and the `sessions` table from `sessions_table_ddl`.
8. Report which folders were written and which rows inserted, then say: **restart Cline** on
   that machine (it caches history), and full-text search will not find it until re-indexed.

**Statuses observed**: `completed`, `failed`, `cancelled`, `idle`, `running`. Keep the archived
one — it is accurate — except `running`, which must never survive: a `running` row with a
foreign `pid` can be treated as a live or orphaned session.

```bash
# (a) copy the folders and rewrite machine-local paths
node -e '
const fs=require("fs"),path=require("path");
const MF=process.argv.find(a=>a.endsWith("manifest.json"))||"manifest.json";
const man=JSON.parse(fs.readFileSync(MF,"utf8"));
const SD=path.join(process.env.HOME,".cline","data","sessions");
console.log("writing under:",SD);                     // confirm this is the machine you mean
const unp=path.resolve(path.dirname(path.resolve(MF)));
const FROM_SD=man.origin.sessions_dir, FROM_HOME=man.origin.home;
let copied=0,rewritten=0,skipped=0;
for(const id of man.sessions){
  let src=path.join(unp,"sessions",id);
  if(!fs.existsSync(src)) src=path.join(unp,id);        // tolerate an archive without the sessions/ level
  if(!fs.existsSync(src)){console.log("MISSING in archive:",id);continue;}
  const dst=path.join(SD,id);
  if(fs.existsSync(dst)){console.log("SKIP (already on target):",id);skipped++;continue;}
  fs.cpSync(src,dst,{recursive:true}); copied++;
  const rec=path.join(dst,id+".json");
  if(!fs.existsSync(rec))continue;
  const r=JSON.parse(fs.readFileSync(rec,"utf8"));
  for(const k of ["cwd","workspace_root","messages_path","compaction_path"])
    if(typeof r[k]==="string") r[k]=r[k].replace(FROM_SD,SD).replace(FROM_HOME,process.env.HOME);
  if(r.metadata&&typeof r.metadata.messagesPath==="string")
    r.metadata.messagesPath=r.metadata.messagesPath.replace(FROM_SD,SD).replace(FROM_HOME,process.env.HOME);
  // trust what actually landed over what was mapped
  for(const [k,suffix] of [["messages_path",".messages.json"],["compaction_path",".compaction.json"]]){
    const p=path.join(dst,id+suffix);
    if(fs.existsSync(p)) r[k]=p; else if(r[k]&&!fs.existsSync(r[k])) delete r[k];
  }
  r.pid=0; if(r.status==="running") r.status="idle";
  fs.writeFileSync(rec,JSON.stringify(r,null,2)); rewritten++;
}
console.log(`folders copied: ${copied}, records rewritten: ${rewritten}, skipped: ${skipped}`);
' manifest.json

# (b) snapshot the live index db and register the transferred rows
node -e '
const fs=require("fs"),path=require("path"),{DatabaseSync}=require("node:sqlite");
const MF=process.argv.find(a=>a.endsWith("manifest.json"))||"manifest.json";
const man=JSON.parse(fs.readFileSync(MF,"utf8"));
const DB=path.join(process.env.HOME,".cline","data","db","sessions.db");
if(fs.existsSync(DB)){
  // VACUUM INTO refuses an existing file and needs a single-quoted literal, not JSON's double
  let snap=DB+".pre-transfer-"+new Date().toISOString().replace(/[:.]/g,"-");
  for(let i=1;fs.existsSync(snap);i++) snap=DB+".pre-transfer-"+new Date().toISOString().replace(/[:.]/g,"-")+"-"+i;
  const d=new DatabaseSync(DB);
  d.exec("VACUUM INTO '"+snap.replace(/'/g,"''")+"'");
  d.close(); console.log("snapshot:",snap);
}
const d=new DatabaseSync(DB);
if(!d.prepare("select name from sqlite_master where type=? and name=?").get("table","sessions")){
  if(!man.sessions_table_ddl)throw new Error("target has no sessions table and the archive has no DDL");
  d.exec(man.sessions_table_ddl); console.log("created sessions table from archived DDL");
}
let added=0,skipped=0;
for(const row of man.db_rows){
  const cols=Object.keys(row);                        // NOT NULL-safe: use the archived set
  const id=row.session_id;
  if(d.prepare("select 1 x from sessions where session_id=?").get(id)){skipped++;continue;}
  d.prepare("insert into sessions ("+cols.map(c=>`"${c}"`).join(",")+") values ("+cols.map(()=>"?").join(",")+")")
   .run(...cols.map(c=>c==="pid"?0:(c==="status"&&row[c]==="running"?"idle":row[c]))); added++;
}
d.close();
console.log(`rows inserted: ${added}, already present (left untouched): ${skipped}`);
' manifest.json
```

## 7. Ship to another machine

Needs **key-based** ssh — nothing here can answer a password prompt; if that is not set up,
`pack`, copy the zip by hand, and restore on the target.

```bash
ssh -o BatchMode=yes -o ConnectTimeout=10 <host> 'node --version && echo HOME=$HOME && mkdir -p "$HOME/.cline/inbox"'
scp "<archive>.zip" "<host>:~/.cline/inbox/"
ssh -o BatchMode=yes <host> 'cd ~/.cline/inbox && unzip -o "<archive>.zip" && node -e "<§6 restore, passing manifest.json>"'
```

Probe `node --version` first: without it the target cannot be registered — say so instead of
half-transferring. PowerShell: same sequence with `ssh`/`scp` (bundled OpenSSH), and
`Expand-Archive` in place of `unzip`.

## 8. Non-negotiables

- **Never** overwrite the target's `sessions.db` wholesale and never delete rows: that destroys
  the history already there. Insert the transferred ids, back up first.
- Confirm the details card with the user before shipping when a title matched partially.
- Archives contain complete transcripts, secrets included: `chmod 600`, never paste transcript
  contents into chat, and warn before shipping to a machine the user does not control.
- A folder copied without its index row is a failed transfer — verify with `list` on the target.

| Symptom | Cause |
| --- | --- |
| Restored session not in history | Cline not restarted, rows not inserted, or the wrong user's data dir. |
| Session opens empty / transcript missing | `messages_path` still points at the source machine (§6.4). |
| `NOT NULL constraint failed` on insert | A partial column list was written — use the archived row's columns. |
| Snapshot misses newest sessions | The `.db` file was copied instead of using `VACUUM INTO` (§6.5). |
| Several sessions match a title | Normal for forks — list the candidates and ask. |
| Not found by search but opens fine | Expected: the FTS index was not rebuilt (§3.5). |



