---
name: release
description: Create a versioned release for an Emacs Lisp package. Use when the user says "release", "cut a release", "tag a release", "publish version X.Y.Z", or wants to bump the version and create a git tag. Handles version metadata in .el file headers, CHANGELOG.md updates, git tagging, and Codeberg/Gitea release creation via API.
---

# Release

Create a release by updating all version metadata, committing, tagging, and optionally publishing release notes to the forge.

## Workflow

### 1. Determine version

Ask the user for the version if not provided. Use semantic versioning (MAJOR.MINOR.PATCH).

### 2. Validate preconditions

- Working tree must be clean (`git status --porcelain` is empty)
- `make all` (or equivalent build/test command) must pass
- CHANGELOG.md must have an `## [Unreleased]` section with content, OR the version section must already exist (for the initial release case where Unreleased may be empty)

### 3. Update version metadata

Update `;; Version:` in the main `.el` file header:

```
;; Version: X.Y.Z
```

Find the main package file by looking for the file with `Package-Requires` in its header. Only this file carries the version — submodule `.el` files do not have `Version:` headers in standard Emacs packages.

### 4. Update CHANGELOG.md

If `## [Unreleased]` has content, move it under a new version heading:

```markdown
## [Unreleased]

## [X.Y.Z] - YYYY-MM-DD

(moved content here)
```

Update the link references at the bottom:

```markdown
[Unreleased]: https://FORGE_URL/compare/vX.Y.Z...HEAD
[X.Y.Z]: https://FORGE_URL/releases/tag/vX.Y.Z
```

Derive the forge URL from `git remote get-url origin`.

### 5. Commit and tag

```sh
git add -A
git commit -m "release: vX.Y.Z"
git tag -a vX.Y.Z -m "vX.Y.Z"
```

### 6. Push

```sh
git push origin main --follow-tags
```

Ask for confirmation before pushing.

### 7. Create forge release

Detect forge type from `git remote get-url origin`.

#### Codeberg / Gitea / Forgejo

Extract release notes from CHANGELOG.md (everything between `## [X.Y.Z]` and the next `##` heading). Use python3 to build the JSON payload — release notes contain backticks and special characters that break shell-level `jq --arg`:

```sh
python3 -c "
import json
body = open('/tmp/release-notes.md').read()
print(json.dumps({'tag_name': 'vX.Y.Z', 'name': 'vX.Y.Z', 'body': body}))
" > /tmp/release-payload.json
```

Read the API token from `~/.config/fgj/config.yaml` (the `fgj` Forgejo CLI config):

```yaml
hosts:
    codeberg.org:
        token: <TOKEN>
```

POST to the Gitea releases API:

```sh
curl -s -X POST "https://FORGE_HOST/api/v1/repos/OWNER/REPO/releases" \
  -H "Authorization: token $TOKEN" \
  -H "Content-Type: application/json" \
  -d @/tmp/release-payload.json
```

**Troubleshooting:**
- 404 "target couldn't be found" with correct repo/tag usually means the token lacks write permissions (Codeberg returns 404 not 403). Check with: `curl -s "https://FORGE_HOST/api/v1/repos/OWNER/REPO" -H "Authorization: token $TOKEN" | jq .permissions` — needs `push: true`.
- Same 404 can also mean **releases are disabled** on the repo (Settings > Units > Releases). The user must enable this in the Codeberg web UI.
- The `fgj release create` CLI command exists but may fail with "target couldn't be found" even when the curl API works. Prefer the direct API call.

#### GitHub

Use `gh release create`:

```sh
gh release create vX.Y.Z --title "vX.Y.Z" --notes-file /tmp/release-notes.md
```

#### No token available

Skip forge release creation. Inform the user the tag is pushed and they can create the release manually on the web UI.
