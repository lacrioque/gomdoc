---
name: gomdoc-setup
description: Set up gomdoc MCP server for a project. Installs the latest gomdoc release from GitHub, asks for the markdown documentation folder, starts gomdoc there, configures Claude Code settings, and generates CLAUDE.md instructions. Use when you want to give an AI agent structured access to a project's markdown documentation.
argument-hint: [docs-directory]
---

# Set up gomdoc MCP Server

Install the latest gomdoc release, ask where the project's markdown
documentation lives, start gomdoc there, and connect it as an MCP server so
AI agents get structured access to the documentation.

Documentation directory: $ARGUMENTS

## Steps

### 1. Install the latest gomdoc release

Look up the latest release and the installed version:

```
curl -fsSL https://api.github.com/repos/lacrioque/gomdoc/releases/latest | grep '"tag_name"' | cut -d'"' -f4
gomdoc -version
```

If `gomdoc` is missing or older than the latest release, download the latest
version from GitHub with the installer in non-interactive mode:

```
curl -fsSL https://raw.githubusercontent.com/lacrioque/gomdoc/main/install.sh | sh -s -- --non-interactive --no-skill
```

Non-interactive mode never prompts. It installs to `/usr/local/bin` when
that is writable and falls back to `~/.local/bin` otherwise; if the
installer warns that the directory is not on PATH, call gomdoc by its full
path in the following steps and pass the warning on to the user.

Confirm that `gomdoc -version` now prints the latest release tag. Stop and
report the error if the download fails; do not continue with an old or
missing binary.

### 2. Ask for the documentation folder

If a directory was given above, use it. Otherwise ask the user where the
project's markdown documentation lives. Do not pick a folder silently.

Offer the candidates that exist in the project as suggestions (docs/,
documentation/, doc/, wiki/, or the project root if it contains markdown
files), and accept any other path the user names.

Resolve the answer to an absolute path, check that it exists and contains at
least one `.md` file, and ask again if it does not.

### 3. Configure MCP server


gomdoc serves MCP on `/mcp/` alongside the HTTP server via SSE transport.

Create or update `.claude/settings.json`:

```json
{
  "mcpServers": {
    "docs": {
      "type": "sse",
      "url": "http://localhost:7331/mcp/"
    }
  }
}
```

If `.claude/settings.json` already exists, merge the `mcpServers` entry
without overwriting other settings.

### 4. Add agent instructions

Append the following section to the project's CLAUDE.md (create it if it
does not exist). If CLAUDE.md already contains a "Documentation Access"
section, skip this step.

```markdown
### Documentation Access

This project has a gomdoc MCP server connected as "docs" that provides
structured access to project documentation. Use it as follows:

**Finding information:**
- Call `help` for the full usage guide
- Call `browse_topics` to see all available documentation headings
- Call `search_documents` with keywords to find relevant documents
- Call `get_outline` to see a document's table of contents
- Call `read_section` to read a specific section by heading text

**Rules:**
- Always search or browse before reading full documents
- Prefer `read_section` over `read_document` to save context
- Use keyword queries, not natural language sentences
- Check documentation before making assumptions about project conventions
```

### 5. Run gomdoc in the documentation folder

Start gomdoc as a background process, serving the folder from step 2:

```
gomdoc -dir <absolute-path-to-docs>
```

If port 7331 is already in use, check whether a gomdoc instance is already
serving the same folder. If it is, keep it. If something else holds the
port, tell the user and ask which port to use, then start gomdoc with
`-port <port>` and use the same port in the URL from step 3.

### 6. Verify

Check that the server answers:

```
curl -fsS -o /dev/null -w '%{http_code}\n' http://localhost:7331/
```

Report the number of markdown files found in the directory.

### 7. Summary

Tell the user:
- Which gomdoc version is installed
- Which documentation folder is being served, and on which URL
- Where the MCP server was configured
- How many documents are available
- That gomdoc runs only as long as this background process; after a reboot
  they start it again with `gomdoc -dir <absolute-path-to-docs>`
- That they can use `/gomdoc-setup` again if the docs directory changes
- They should restart Claude Code for the MCP server to connect
