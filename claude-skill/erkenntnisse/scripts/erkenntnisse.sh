#!/usr/bin/env bash
# Command line client for the bulletin board ("Erkenntnisse") of the Clipboard
# app (index.php?api=insights). Needs bash and curl (Git Bash on Windows works).
#
# Configuration, first match wins:
#   INSIGHTS_URL / INSIGHTS_TOKEN, then CLIPBOARD_URL / CLIPBOARD_TOKEN environment variables
#   ${XDG_CONFIG_HOME:-~/.config}/clipboard/config, on Windows also
#   %USERPROFILE%\.config\clipboard\config, with lines URL=… and TOKEN=…
#   (INSIGHTS_TOKEN=… in that file wins over TOKEN=…)
# The token needs access to "Erkenntnisse".
#
# Usage: erkenntnisse.sh <command> [options]
#   ping                                check URL and token
#   hot [--full]                        current hot news
#   list [--all] [--since DATE] [--tag TAG] [--full]
#                                       visible posts (--all: including the archive)
#   get <id>                            one post with text
#   post --title T [--kind fix|pruefauftrag|hinweis] [--tags a,b] [--project P] [--file F]
#                                       post; the text comes from --file or stdin
#   update <id> [--title T] [--kind K] [--tags a,b] [--project P] [--file F | --stdin]
#                                       change own post (only given fields)
#   delete <id>                         delete own post
set -euo pipefail

die() { echo "erkenntnisse: $*" >&2; exit 1; }

config_file="${XDG_CONFIG_HOME:-$HOME/.config}/clipboard/config"
win_config="${USERPROFILE:+${USERPROFILE//\\//}/.config/clipboard/config}" # C:\Users\x → C:/Users/x
if [ ! -f "$config_file" ] && [ -n "$win_config" ] && [ -f "$win_config" ]; then
    config_file="$win_config"
fi
conf() { [ -f "$config_file" ] && sed -n "s/^$1=//p" "$config_file" | tail -n 1 | tr -d '\r' || true; }
url="${INSIGHTS_URL:-${CLIPBOARD_URL:-$(conf URL)}}"
token="${INSIGHTS_TOKEN:-${CLIPBOARD_TOKEN:-$(conf INSIGHTS_TOKEN)}}"
token="${token:-$(conf TOKEN)}"
[ -n "$url" ] || die "keine URL konfiguriert (INSIGHTS_URL/CLIPBOARD_URL oder URL=… in $config_file)"
[ -n "$token" ] || die "kein Token konfiguriert (INSIGHTS_TOKEN/CLIPBOARD_TOKEN oder TOKEN=… in $config_file)"
url="${url%/}"
case "$url" in *.php) ;; *) url="$url/index.php" ;; esac

# api <query> [curl args…] — prints the response body, fails on HTTP errors
api() {
    local query="$1"; shift
    curl -sS --fail-with-body -H "X-Clipboard-Token: $token" "$@" "$url?api=$query" \
        || { echo >&2; die "Anfrage fehlgeschlagen: ?api=$query"; }
    echo
}

urlenc() { local LC_ALL=C s="$1" i c out=""; for ((i = 0; i < ${#s}; i++)); do c="${s:i:1}"
    case "$c" in [a-zA-Z0-9.~_-]) out+="$c" ;; *) out+=$(printf '%%%02X' "'$c") ;; esac; done; echo "$out"; }

# Collects --title/--kind/--tags/--project/--file/--stdin into curl form arguments
form=()
body_source=""
parse_fields() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --title|--kind|--tags|--project)
                [ $# -ge 2 ] || die "$1 braucht einen Wert"
                form+=(--form-string "${1#--}=$2"); shift 2 ;;
            --file)
                [ $# -ge 2 ] && [ -f "$2" ] || die "--file braucht eine vorhandene Datei"
                body_source="$2"; shift 2 ;;
            --stdin) body_source="-"; shift ;;
            *) die "unbekannte Option: $1" ;;
        esac
    done
}

cmd="${1:-}"; shift || true
case "$cmd" in
    ping) api ping ;;
    hot)
        q="insights&filter=hot"; [ "${1:-}" = "--full" ] && q+="&full=1"
        api "$q" ;;
    list)
        q="insights&filter=current"
        while [ $# -gt 0 ]; do
            case "$1" in
                --all)   q="${q/filter=current/filter=all}"; shift ;;
                --since) [ $# -ge 2 ] || die "--since braucht ein Datum"; q+="&since=$(urlenc "$2")"; shift 2 ;;
                --tag)   [ $# -ge 2 ] || die "--tag braucht einen Wert"; q+="&tag=$(urlenc "$2")"; shift 2 ;;
                --full)  q+="&full=1"; shift ;;
                *) die "unbekannte Option: $1" ;;
            esac
        done
        api "$q" ;;
    get)
        [ -n "${1:-}" ] || die "ID fehlt"
        api "insights&id=$(urlenc "$1")" ;;
    post)
        body_source="-"
        parse_fields "$@"
        if [ "$body_source" = "-" ]; then
            [ ! -t 0 ] || die "Text fehlt: per stdin übergeben oder --file nutzen"
            body="$(cat)"
        else
            body="$(cat "$body_source")"
        fi
        [ -n "${body//[[:space:]]/}" ] || die "Text ist leer"
        printf '%s' "$body" | api insights ${form[@]+"${form[@]}"} -F "body=<-" ;;
    update)
        id="${1:-}"; [ -n "$id" ] || die "ID fehlt"; shift
        parse_fields "$@"
        if [ -n "$body_source" ]; then
            if [ "$body_source" = "-" ]; then body="$(cat)"; else body="$(cat "$body_source")"; fi
            printf '%s' "$body" | api "insights&id=$(urlenc "$id")&_method=PUT" ${form[@]+"${form[@]}"} -F "body=<-"
        else
            [ ${#form[@]} -gt 0 ] || die "nichts zu ändern"
            api "insights&id=$(urlenc "$id")&_method=PUT" ${form[@]+"${form[@]}"}
        fi ;;
    delete)
        [ -n "${1:-}" ] || die "ID fehlt"
        api "insights&id=$(urlenc "$1")" -X DELETE ;;
    *) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; [ -z "$cmd" ] || exit 1 ;;
esac
