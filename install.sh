#!/bin/sh
set -e

# gomdoc installer
# Usage: curl -fsSL https://raw.githubusercontent.com/lacrioque/gomdoc/main/install.sh | sh
# With version: curl -fsSL ... | sh -s -- v2.0.1
# List versions: curl -fsSL ... | sh -s -- --list
# AI agents / CI: curl -fsSL ... | sh -s -- --non-interactive --with-skill

REPO="lacrioque/gomdoc"
DEFAULT_INSTALL_DIR="/usr/local/bin"
USER_INSTALL_DIR="$HOME/.local/bin"
# Remember whether the caller chose the directory: an explicit choice is
# never silently replaced by the non-interactive fallback.
INSTALL_DIR_WAS_SET="${INSTALL_DIR:+1}"
INSTALL_DIR="${INSTALL_DIR:-$DEFAULT_INSTALL_DIR}"
VERSION="latest"
ACTION="install"
NON_INTERACTIVE="${GOMDOC_NONINTERACTIVE:-0}"
# ask | yes | no
SKILL_MODE="ask"

usage() {
    echo "gomdoc installer"
    echo ""
    echo "Usage:"
    echo "  curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | sh"
    echo "  curl -fsSL ... | sh -s -- [options]"
    echo ""
    echo "Options:"
    echo "  --help             Show this help message"
    echo "  --list             List available versions"
    echo "  --non-interactive  Never prompt, for AI agents and CI (alias: --yes, -y)."
    echo "                     Never asks for a sudo password: falls back to"
    echo "                     $USER_INSTALL_DIR when $DEFAULT_INSTALL_DIR is not writable."
    echo "  --with-skill       Install the Claude Code skill without asking"
    echo "  --no-skill         Do not install the Claude Code skill"
    echo "  v2.0.1             Install a specific version"
    echo "  latest             Install the latest version (default)"
    echo ""
    echo "Environment:"
    echo "  INSTALL_DIR            Installation directory (default: $DEFAULT_INSTALL_DIR)"
    echo "  GOMDOC_NONINTERACTIVE  Set to 1 for the same effect as --non-interactive"
}

parse_args() {
    for ARG in "$@"; do
        case "$ARG" in
            --help|-h) ACTION="help" ;;
            --list|-l) ACTION="list" ;;
            --non-interactive|--yes|-y) NON_INTERACTIVE=1 ;;
            --with-skill) SKILL_MODE="yes" ;;
            --no-skill) SKILL_MODE="no" ;;
            -*) echo "Error: unknown option: $ARG" && usage && exit 1 ;;
            *) VERSION="$ARG" ;;
        esac
    done
}

list_versions() {
    echo "Available versions:"
    curl -fsSL "https://api.github.com/repos/$REPO/releases" \
        | grep '"tag_name"' \
        | cut -d'"' -f4
}

detect_platform() {
    OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
    ARCH="$(uname -m)"

    case "$OS" in
        linux)
            case "$ARCH" in
                x86_64|amd64) PLATFORM="linux-amd64" ;;
                *) echo "Error: unsupported Linux architecture: $ARCH" && exit 1 ;;
            esac
            ;;
        darwin)
            case "$ARCH" in
                arm64)  PLATFORM="macos-silicon" ;;
                x86_64)
                    echo "Note: only Apple Silicon builds are provided, using Rosetta compatibility."
                    PLATFORM="macos-silicon"
                    ;;
                *) echo "Error: unsupported macOS architecture: $ARCH" && exit 1 ;;
            esac
            ;;
        mingw*|msys*|cygwin*)
            PLATFORM="windows-amd64"
            ;;
        *)
            echo "Error: unsupported OS: $OS" && exit 1
            ;;
    esac

    EXT="tar.gz"
    if [ "$PLATFORM" = "windows-amd64" ]; then
        EXT="zip"
    fi

    echo "Detected platform: $PLATFORM"
}

resolve_version() {
    if [ "$VERSION" = "latest" ]; then
        VERSION="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" | grep '"tag_name"' | cut -d'"' -f4)"
        if [ -z "$VERSION" ]; then
            echo "Error: could not determine latest version" && exit 1
        fi
    fi
    echo "Version: $VERSION"
}

download_and_install() {
    URL="https://github.com/$REPO/releases/download/$VERSION/gomdoc-$PLATFORM.$EXT"
    TMPDIR="$(mktemp -d)"
    trap 'rm -rf "$TMPDIR"' EXIT

    echo "Downloading $URL"
    HTTP_CODE="$(curl -fsSL -o "$TMPDIR/gomdoc.$EXT" -w '%{http_code}' "$URL" 2>/dev/null)" || true

    if [ ! -f "$TMPDIR/gomdoc.$EXT" ] || [ "$(wc -c < "$TMPDIR/gomdoc.$EXT")" -lt 1000 ]; then
        echo "Error: download failed. Check that version $VERSION exists."
        echo "Run with --list to see available versions."
        exit 1
    fi

    if [ "$EXT" = "zip" ]; then
        unzip -o "$TMPDIR/gomdoc.$EXT" -d "$TMPDIR" >/dev/null
    else
        tar -xzf "$TMPDIR/gomdoc.$EXT" -C "$TMPDIR"
    fi

    BINARY="$(find "$TMPDIR" -name 'gomdoc*' -not -name '*.tar.gz' -not -name '*.zip' -type f | head -1)"
    if [ -z "$BINARY" ]; then
        echo "Error: binary not found in archive" && exit 1
    fi

    chmod +x "$BINARY"

    place_binary "$BINARY"

    echo ""
    echo "gomdoc $VERSION installed to $INSTALL_DIR/gomdoc"
    warn_if_not_on_path
}

# Moves the binary into INSTALL_DIR. Interactive runs may prompt for sudo;
# non-interactive runs must never block on a password prompt.
place_binary() {
    mkdir -p "$INSTALL_DIR" 2>/dev/null || true

    if [ -w "$INSTALL_DIR" ]; then
        mv "$1" "$INSTALL_DIR/gomdoc"
        return
    fi

    if [ "$NON_INTERACTIVE" != "1" ]; then
        echo "Installing to $INSTALL_DIR (requires sudo)"
        sudo mkdir -p "$INSTALL_DIR"
        sudo mv "$1" "$INSTALL_DIR/gomdoc"
        return
    fi

    if sudo -n true 2>/dev/null; then
        sudo -n mkdir -p "$INSTALL_DIR"
        sudo -n mv "$1" "$INSTALL_DIR/gomdoc"
        return
    fi

    if [ -n "$INSTALL_DIR_WAS_SET" ]; then
        echo "Error: $INSTALL_DIR is not writable and sudo needs a password (non-interactive mode)."
        exit 1
    fi

    echo "$INSTALL_DIR is not writable; installing to $USER_INSTALL_DIR instead."
    INSTALL_DIR="$USER_INSTALL_DIR"
    mkdir -p "$INSTALL_DIR"
    mv "$1" "$INSTALL_DIR/gomdoc"
}

warn_if_not_on_path() {
    case ":$PATH:" in
        *":$INSTALL_DIR:"*) return ;;
    esac
    echo "Warning: $INSTALL_DIR is not on PATH. Add it with:"
    echo "  export PATH=\"$INSTALL_DIR:\$PATH\""
}

install_skill() {
    SKILL_DIR="$HOME/.claude/skills/gomdoc-setup"
    SKILL_URL="https://raw.githubusercontent.com/$REPO/main/.claude/skills/gomdoc-setup/SKILL.md"

    if [ "$SKILL_MODE" = "no" ]; then
        return
    fi

    echo ""
    echo "Claude Code skill available: /gomdoc-setup"
    echo "  Configures gomdoc MCP for any project with a single command."

    if [ "$SKILL_MODE" = "yes" ]; then
        download_skill
        return
    fi

    # Check if we can prompt interactively
    if [ "$NON_INTERACTIVE" = "1" ] || [ ! -t 0 ]; then
        echo ""
        echo "To install the skill globally, run:"
        echo "  mkdir -p $SKILL_DIR && curl -fsSL $SKILL_URL -o $SKILL_DIR/SKILL.md"
        return
    fi

    printf "\nInstall the Claude Code skill globally? [y/N] "
    read -r REPLY < /dev/tty

    case "$REPLY" in
        [yY]|[yY][eE][sS])
            download_skill
            ;;
        *)
            echo "Skipped. You can install later with:"
            echo "  mkdir -p $SKILL_DIR && curl -fsSL $SKILL_URL -o $SKILL_DIR/SKILL.md"
            ;;
    esac
}

download_skill() {
    mkdir -p "$SKILL_DIR"
    if curl -fsSL -o "$SKILL_DIR/SKILL.md" "$SKILL_URL"; then
        echo "Skill installed to $SKILL_DIR"
        echo "Use /gomdoc-setup in any project to configure the MCP server."
        return
    fi
    echo "Warning: could not download skill file."
    echo "You can install it manually from: $SKILL_URL"
}

print_summary() {
    echo ""
    echo "Get started:"
    echo "  gomdoc -dir /path/to/docs        # HTTP server + MCP on /mcp/"
}

parse_args "$@"

case "$ACTION" in
    help)
        usage
        exit 0
        ;;
    list)
        list_versions
        exit 0
        ;;
esac

detect_platform
resolve_version
download_and_install
install_skill
print_summary
