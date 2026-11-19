# Agent recovery journals

Use `refs/agent/rewrites` for git-good history changes and `refs/agent/prune` for approved
branch deletions. Both refs point permanently at the same empty root commit. Append recovery
records to their reflogs without moving either ref.

These refs belong to the shared repository, so their logs survive linked-worktree removal.
Duplicate records share Git objects. A later record can extend a commit's recovery window.

## Before initialization

The shell examples use Bash.
Read this procedure before changing history or deleting refs. Check every command's exit status.

Inspect the fetch refspecs and mirror settings of remotes involved in the operation. Stop if a
mirror or fetch destination can overwrite or prune `refs/agent/*`. These refs are excluded from
ordinary branch/tag pushes, but explicit refspecs and `push --mirror` can include them.
Reflogs themselves are local and are not transferred by a push.

### Configure retention

Use existing `gc "refs/agent/*"` settings. Set any missing expiry value to `90.days` locally;
ask before changing an existing different value. Run only the command for an unset value:

```bash
git config --local 'gc.refs/agent/*.reflogExpire' 90.days
git config --local 'gc.refs/agent/*.reflogExpireUnreachable' 90.days
```

Inspect existing `gc.<pattern>.reflogExpire*` settings for conflicting patterns before relying
on this window. Stop if the effective retention cannot be established. Explicit expiry,
configuration changes, ref deletion, or repository loss can remove recovery data sooner.
For longer-term retention, use a separately retained ref or bundle.

### Initialize journals

Run this idempotent template. It reuses a validated anchor, creates missing refs in one transaction,
and repairs missing reflogs. Unexpected refs fail without being overwritten.

```bash
(
  set -euo pipefail
  unset GIT_COMMITTER_DATE
  journals=(refs/agent/rewrites refs/agent/prune)
  missing=()
  anchor=
  emptyTree=$(git hash-object -w -t tree --stdin </dev/null)

  for journal in "${journals[@]}"; do
    entry=$(git for-each-ref --format='%(refname) %(objectname) %(symref)' "$journal")
    if [[ -z "$entry" ]]; then
      missing+=("$journal")
      continue
    fi
    read -r ref tip symbolic <<<"$entry"
    [[ "$ref" == "$journal" && -z "$symbolic" ]] || {
      echo "Unexpected journal ref: $journal" >&2; exit 1;
    }
    [[ -z "$anchor" || "$anchor" == "$tip" ]] || {
      echo "Journal anchors disagree" >&2; exit 1;
    }
    anchor=$tip
  done

  if [[ -z "$anchor" ]]; then
    anchor=$(git commit-tree "$emptyTree" -m "Agent recovery journal anchor" </dev/null)
  else
    [[ "$(git --no-replace-objects cat-file -t "$anchor")" == commit ]]
    headers=$(git --no-replace-objects cat-file commit "$anchor")
    headers=${headers%%$'\n\n'*}
    [[ "$headers" == "tree $emptyTree"$'\n'* && "$headers" != *$'\nparent '* ]] || {
      echo "Expected an empty root commit: $anchor" >&2; exit 1;
    }
  fi

  if (( ${#missing[@]} )); then
    {
      printf 'start\n'
      for journal in "${missing[@]}"; do
        printf 'create %s %s\n' "$journal" "$anchor"
      done
      printf 'prepare\ncommit\n'
    } | git update-ref --no-deref --create-reflog -m "agent: initialize journals" --stdin
  fi

  for journal in "${journals[@]}"; do
    [[ "$(git rev-parse --verify "$journal")" == "$anchor" ]]
    if ! git reflog exists "$journal"; then
      git reflog write "$journal" "$anchor" "$anchor" "agent: restore journal log"
    fi
    git reflog exists "$journal"
    [[ "$(git rev-parse --verify "$journal")" == "$anchor" ]]
  done
  printf 'Recovery anchor: %s\n' "$anchor"
)
```

A concurrent creation can make the transaction fail. Rerun the template to validate and reuse the
winning refs. Recreating a missing log cannot recover lost entries. Use the printed full anchor
ID in later commands. An empty-tree ref is unsuitable: `git reflog show` displays no entries for it.

## Record a recovery point

Resolve the source tip to a full commit ID before starting the operation. Keep that ID in
`$savedTip` for comparisons and recovery; the journal ref itself always resolves to the anchor.
Set `$journal` to the owning tool's exact ref and `$anchor` to the validated anchor ID.
Set `$message` to one line naming the operation, original fully-qualified ref, and any useful
user hint. Do not include secrets or interpolate hints into shell command text.

```bash
(
  unset GIT_COMMITTER_DATE
  git reflog write "$journal" "$anchor" "$savedTip" "$message"
)
git reflog show --format='%H%x09%gs' "$journal"
```

Abort the history change or deletion if recording fails. Verify the listing contains the full
saved ID and normalized message before proceeding. Match the record itself rather than a
numeric reflog index, since other agents can append concurrently.

`git reflog write` records a journal entry without changing the anchor. Its old/new IDs
describe recovery data rather than a real ref transition. Record every affected tip separately;
the same commit may appear in both journals.

## Find and restore

List the journal with full IDs, dates, and hints:

```bash
git reflog show --date=iso --format='%H %gD %gs' "$journal"
```

Select the saved full ID from the matching record. To retain or recover it, create a branch
with `git branch <recovery-name> <saved-id>`, following the local worktree workflow.
Before resetting an existing branch, separately protect any new uncommitted work.

Normal maintenance expires journal entries after the configured window. Objects become
collectible only when no remaining ref or reflog retains them; collection need not happen
immediately. The latest recovery record also expires. The permanent anchor retains only an
empty root commit and its empty tree, with no project ancestry.

A journal protects committed objects only. It cannot restore uncommitted, untracked, or
ignored files, undo remote side effects, or replace authorization to publish or discard work.

## Migrate existing recovery data

When encountered, migrate `refs/prune/graveyard` into `refs/agent/prune` and identifiable
agent-created safety branches into `refs/agent/rewrites`. Establish a branch's backup purpose
from its creation records or known operation; its name alone is insufficient. Keep ordinary,
protected, worktree-backed, and uncertain branches in the normal branch-review flow.

For each source, snapshot its full tip and every reflog entry, including both old and new object
IDs. With Git's files backend, read the raw log at `git rev-parse --git-path "logs/$source"`;
`git reflog show` omits old IDs. For other backends, require a complete export; retain the source
and report the blocker if one is unavailable. Copy every existing commit they retain, including
the source tip, with the recording procedure above. For each source entry, include its original
full old/new ID pair, date, refname, and hint in the new messages; label which side each saved
commit represents. Verify every entry's pair and metadata, including duplicate multiplicity,
before removing its source.

Each migrated entry receives the current timestamp with `GIT_COMMITTER_DATE` unset. Its
90-day recovery window starts at migration; original dates remain in the message for provenance.
For a safety branch, confirm no worktree uses it. For either source kind, hold a prepared deletion
through the final verification: tip checks alone miss reflog appends that leave the tip unchanged.
After copying, hold an interactive `git update-ref --no-deref --stdin` process open and send:

```text
start
delete <source-full-ref> <snapshotted-full-tip>
prepare
```

Wait for `prepare: ok`. While that process holds the deletion lock, reread the complete source
snapshot and require it to match; recheck destination coverage. Send `commit` only when both
checks pass, require `commit: ok` and exit 0, then verify the source ref and reflog are absent.
Otherwise send `abort` and keep the source. Keep the pipe open throughout verification and use
LF-terminated protocol lines on Windows. Copy before preparing: reftable's lock also blocks
destination appends.

Redirect or retire legacy writers before cutover. A stale writer can recreate a deleted reflog.
If safe cutover cannot be established, retain the source and report what blocks migration.
Migration removes only verified local recovery refs; remote deletion and worktree-file disposal
still require their ordinary authorization.
