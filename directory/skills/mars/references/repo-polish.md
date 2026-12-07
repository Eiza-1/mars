# Repository Polish

Read this for `polish`, when preparing a repo for release, or when the user asks for a better README. A visitor decides in seconds: they need to see what it is, see it working, and see one way to install it. Everything below serves those three.

Contents: 1. First screen, 2. Show it working, 3. Install, 4. Body, 5. Help and footer, 6. Community files, 7. GitHub settings, 8. Releases, 9. Before publishing.

Match the project's scale. A small utility needs a clear README and a LICENSE, not every item here. On client repos, change only what the client asked for, and never add sponsor links, personal contact details, or community files without asking.

## 1. First screen

What shows before the first scroll:

```html
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.svg">
    <img src="docs/logo.svg" alt="Project name" width="320">
  </picture>
</p>

<h3 align="center">One line: what it does for the reader.</h3>
<p align="center">One supporting line: who it is for, or what makes it different.</p>

<p align="center">
  <a href="#features">Features</a> · <a href="#install"><b>Install</b></a> · <a href="#usage">Usage</a> · <a href="docs/">Docs</a> · <a href="#help">Help</a>
</p>

<p align="center">
  <a href="https://github.com/OWNER/REPO/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/OWNER/REPO"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/github/license/OWNER/REPO"></a>
</p>
```

- **Logo or wordmark** centered, as SVG where possible. Give a dark-mode variant with `<picture>` when the mark is dark on transparent, or it disappears on GitHub's dark theme. If there is no logo, use the project name as a clean title; never a small raw icon floating left.
- **Pitch** of one line that names the benefit, not the technology, then one plain supporting line.
- **Link row** of 4 to 7 section links separated by ` · `, with the main action in bold.
- **Badges:** 2 to 5 that report real, live state, in one consistent style: latest release, license, CI status, downloads. A sponsor badge only if the owner has a sponsor page. No badge walls, no decorative badges.
- **Translations row** only when maintained translations exist.
- **Lead paragraph** of 2 to 3 sentences, opening with one bold sentence that says why it matters ("**Free, open source, and runs on your machine.**"), then what it is and what this repo holds.

## 2. Show it working

- Put a real screenshot, GIF, or terminal capture right after the install link or lead paragraph. Set `width`, write alt text, and add a short centered caption: `<p align="center"><sub>Chat, files and a live preview in one window.</sub></p>`.
- For CLI tools, record the terminal with VHS (scripted, reproducible) or asciinema, keep it under 30 seconds and under 5 MB, and show the moment the tool pays off, not the install.
- For tools with a terminal UI or dashboard, a screenshot of the busiest useful screen sells it better than a feature list.
- Check that images read on both light and dark themes. Never fabricate a screenshot; ask the user for one when none exists.

## 3. Install

- **One main path:** a single download link or a single command, first. Link to `releases/latest` so the README never goes stale.
- **Per platform:** a short heading (`Linux / Mac`, `Windows PowerShell`) and one fenced code block each; GitHub adds the copy button. Keep each command copy-paste ready and short; put long flags in the script, not the README.
- **Fold the rest:** secondary methods (from source, Docker, package managers) go under `<details><summary>Other install methods</summary>`.
- **Next step:** right after install, the one command or click that starts it, then a link to the full guide. Say what the user should see.
- Name release files predictably (`Name-1.2.3-windows-x64-setup.exe`) and list them on one line so users find theirs.

## 4. Body

- **Features as benefits:** 4 to 7 bullets that say what the user gets, not how it is built.
- **Support tables** when platforms, hardware, or integrations vary: what is supported, its status (`experimental` where true), and a link to its setup guide.
- **Works with:** a bold, dot-separated line of the tools or platforms it connects to, plus the command that shows setup steps.
- **Long lists** (models, plugins, recipes) fold into `<details>` entries so the page stays scannable.
- **How it works:** a short section or Mermaid diagram covering stack, layout, and data flow. Move long architecture and changelog material into `docs/` and link it.

## 5. Help and footer

- **Help row:** `All guides · Troubleshooting · Report a bug · How it works · Contribute`, linking only pages that exist.
- **Support section** only when the owner wants one: sponsor and donation links, sponsor logos, a supporters list kept in its own file. Ask before adding any of it.
- **Footer row:** `License · Credits and third-party licenses · Privacy`, as applicable.
- **For AI tools:** when the repo has an `AGENTS.md`, `llms.txt`, or a technical reference, one small line pointing to it helps agents set the project up correctly.
- A contact line for partnerships only with an address the owner chose to publish.

## 6. Community files

GitHub turns these into README tabs and sidebar links, which signal a maintained project:

- `LICENSE` (every public repo), `CONTRIBUTING.md` (how to build, test, and send a change), `SECURITY.md` (how to report a vulnerability privately; enable private vulnerability reporting in Settings).
- For projects that take outside contributions: `CODE_OF_CONDUCT.md`, `.github/ISSUE_TEMPLATE/` (bug and feature forms, plus `config.yml` linking docs and discussions), `.github/PULL_REQUEST_TEMPLATE.md`.
- `.github/FUNDING.yml` only for sponsor accounts the owner has.
- Keep each short and specific to this project; a generic template nobody follows is worse than none.

## 7. GitHub settings

Check the current state first:

```bash
gh repo view --json description,homepageUrl,repositoryTopics,licenseInfo,hasIssuesEnabled,hasDiscussionsEnabled
```

- **About:** a description under 160 characters stating what it does, the live URL as homepage, and 5 to 8 lowercase hyphenated topics. Apply with `gh repo edit --description "..." --homepage "..." --add-topic "a,b,c"` after the user confirms.
- **Social preview:** a 1280 x 640 PNG or JPG under 1 MB with a solid background, showing the name, the pitch, and the product. It is uploaded by hand in Settings > Social preview; give the user the file and the steps.
- **Sidebar:** hide Packages and Deployments when empty; keep Releases visible once there is one.

## 8. Releases

- Sync the version across `VERSION` and manifests, tag `vX.Y.Z`, and mark the newest as Latest.
- Notes grouped by user impact (Added, Changed, Fixed, Security), breaking changes first, no raw commit dumps.
- Attach built files with predictable names, and keep install scripts pointing at `releases/latest`.

## 9. Before publishing

- Every relative link and image resolves; open the README on GitHub, not only in an editor.
- It reads at a phone width and on light and dark themes.
- No internal notes, client remarks, or launch checklists (section 3 of SKILL.md).
- Run the section 6 checks on every tracked file before pushing.
- Show the user the new first screen and the About fields before publishing.
