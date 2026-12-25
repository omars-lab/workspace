#!/bin/bash
# Credits: https://github.com/ykdojo/claude-code-tips/blob/main/scripts/README.md

# Color theme: gray, orange, blue, teal, green, lavender, rose, gold, slate, cyan
# Preview colors with: bash scripts/color-preview.sh
COLOR="blue"

# Color codes
C_RESET='\033[0m'
C_GRAY='\033[38;5;245m'  # explicit gray for default text
C_BAR_EMPTY='\033[38;5;238m'
case "$COLOR" in
    orange)   C_ACCENT='\033[38;5;173m' ;;
    blue)     C_ACCENT='\033[38;5;74m' ;;
    teal)     C_ACCENT='\033[38;5;66m' ;;
    green)    C_ACCENT='\033[38;5;71m' ;;
    lavender) C_ACCENT='\033[38;5;139m' ;;
    rose)     C_ACCENT='\033[38;5;132m' ;;
    gold)     C_ACCENT='\033[38;5;136m' ;;
    slate)    C_ACCENT='\033[38;5;60m' ;;
    cyan)     C_ACCENT='\033[38;5;37m' ;;
    *)        C_ACCENT="$C_GRAY" ;;  # gray: all same color
esac

input=$(cat)
(printf '%s' "$input" | lametric statusline-record >/dev/null 2>&1 &)  # claude-clock

# Extract model, directory, and cwd
model=$(echo "$input" | jq -r '.model.display_name // .model.id // "?"')
cwd=$(echo "$input" | jq -r '.cwd // empty')
dir=$(basename "$cwd" 2>/dev/null || echo "?")

# Short tags after the model: context window size (200k, 1M) and effort (L, M, H, XH, Max)
win=$(echo "$input" | jq -r '.context_window.context_window_size // empty')
if [[ -n "$win" ]]; then
    if [[ "$win" -ge 1000000 ]]; then win_tag="$((win / 1000000))M"; else win_tag="$((win / 1000))k"; fi
fi
case "$(echo "$input" | jq -r '.effort.level // empty')" in
    low) effort_tag="L" ;; medium) effort_tag="M" ;; high) effort_tag="H" ;;
    xhigh) effort_tag="XH" ;; max) effort_tag="Max" ;; *) effort_tag="" ;;
esac
tags=$(printf '%s' "${win_tag:-}${win_tag:+${effort_tag:+·}}${effort_tag}")
[[ -n "$tags" ]] && model+=" ${C_GRAY}[${tags}]${C_ACCENT}"

# Get git branch, uncommitted file count, and sync status
branch=""
git_status=""
if [[ -n "$cwd" && -d "$cwd" ]]; then
    branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
    if [[ -n "$branch" ]]; then
        # Count uncommitted files
        file_count=$(git -C "$cwd" --no-optional-locks status --porcelain -uall 2>/dev/null | wc -l | tr -d ' ')

        # Check sync status with upstream
        sync_status=""
        upstream=$(git -C "$cwd" rev-parse --abbrev-ref @{upstream} 2>/dev/null)
        if [[ -n "$upstream" ]]; then
            # Get last fetch time
            fetch_head="$cwd/.git/FETCH_HEAD"
            fetch_ago=""
            if [[ -f "$fetch_head" ]]; then
                fetch_time=$(stat -f %m "$fetch_head" 2>/dev/null || stat -c %Y "$fetch_head" 2>/dev/null)
                if [[ -n "$fetch_time" ]]; then
                    now=$(date +%s)
                    diff=$((now - fetch_time))
                    if [[ $diff -lt 60 ]]; then
                        fetch_ago="<1m ago"
                    elif [[ $diff -lt 3600 ]]; then
                        fetch_ago="$((diff / 60))m ago"
                    elif [[ $diff -lt 86400 ]]; then
                        fetch_ago="$((diff / 3600))h ago"
                    else
                        fetch_ago="$((diff / 86400))d ago"
                    fi
                fi
            fi

            counts=$(git -C "$cwd" rev-list --left-right --count HEAD...@{upstream} 2>/dev/null)
            ahead=$(echo "$counts" | cut -f1)
            behind=$(echo "$counts" | cut -f2)
            if [[ "$ahead" -eq 0 && "$behind" -eq 0 ]]; then
                if [[ -n "$fetch_ago" ]]; then
                    sync_status="synced ${fetch_ago}"
                else
                    sync_status="synced"
                fi
            elif [[ "$ahead" -gt 0 && "$behind" -eq 0 ]]; then
                sync_status="${ahead} ahead"
            elif [[ "$ahead" -eq 0 && "$behind" -gt 0 ]]; then
                sync_status="${behind} behind"
            else
                sync_status="${ahead} ahead, ${behind} behind"
            fi
        else
            sync_status="no upstream"
        fi

        # Build git status string
        if [[ "$file_count" -eq 0 ]]; then
            git_status="(0 files uncommitted, ${sync_status})"
        elif [[ "$file_count" -eq 1 ]]; then
            # Show the actual filename when only one file is uncommitted
            single_file=$(git -C "$cwd" --no-optional-locks status --porcelain -uall 2>/dev/null | head -1 | sed 's/^...//')
            git_status="(${single_file} uncommitted, ${sync_status})"
        else
            git_status="(${file_count} files uncommitted, ${sync_status})"
        fi
    fi
fi

# Get transcript path for context calculation and last message feature
transcript_path=$(echo "$input" | jq -r '.transcript_path // empty')

# Get context window size from JSON (accurate), but calculate tokens from transcript
# (more accurate than total_input_tokens which excludes system prompt/tools/memory)
# See: github.com/anthropics/claude-code/issues/13652
max_context=$(echo "$input" | jq -r '.context_window.context_window_size // 200000')

# Measure against the auto-compact window, not the full model window: with 1M on and
# autoCompactWindow 400000, compaction runs near 400k, and context_window_size (1M) would
# make the bar read ~37% at that point. The JSON has no compact field, so read it the way
# Claude Code does: env var first, then settings (local > project > user; a per-model
# modelSettings value beats the top-level key in the same file). Capped at the model window.
compact_window="${CLAUDE_CODE_AUTO_COMPACT_WINDOW:-}"
if [[ -z "$compact_window" ]]; then
    model_id=$(echo "$input" | jq -r '.model.id // empty')
    cfg_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
    for f in "$cwd/.claude/settings.local.json" "$cwd/.claude/settings.json" \
             "$cfg_dir/settings.local.json" "$cfg_dir/settings.json"; do
        [[ -f "$f" ]] || continue
        compact_window=$(jq -r --arg m "$model_id" \
            '.modelSettings[$m].autoCompactWindow // .autoCompactWindow // empty' "$f" 2>/dev/null)
        [[ -n "$compact_window" ]] && break
    done
fi
# "auto" (what /autocompact saves) and no setting at all both mean Anthropic's tuned
# default: 400k on native-1M models, the model's own limit otherwise (docs: model-config,
# "Default auto-compact thresholds").
if [[ -z "$compact_window" || "$compact_window" == "auto" ]]; then
    if [[ "$max_context" -ge 1000000 ]]; then compact_window=400000; else compact_window="$max_context"; fi
fi
if [[ "$compact_window" =~ ^[0-9]+$ && "$compact_window" -lt "$max_context" ]]; then
    max_context="$compact_window"
    ctx_tag="$((max_context / 1000))k"   # e.g. "400k"; the model tag still shows [1M]
fi
max_k=$((max_context / 1000))
ctx_tag="${ctx_tag:-${win_tag:-${max_k}k}}"

# Calculate context bar from transcript
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
    context_length=$(jq -s '
        map(select(.message.usage and .isSidechain != true and .isApiErrorMessage != true)) |
        last |
        if . then
            (.message.usage.input_tokens // 0) +
            (.message.usage.cache_read_input_tokens // 0) +
            (.message.usage.cache_creation_input_tokens // 0)
        else 0 end
    ' < "$transcript_path")

    # 20k baseline: includes system prompt (~3k), tools (~15k), memory (~300),
    # plus ~2k for git status, env block, XML framing, and other dynamic context
    baseline=20000
    bar_width=10

    if [[ "$context_length" -gt 0 ]]; then
        pct=$((context_length * 100 / max_context))
        pct_prefix=""
    else
        # At conversation start, ~20k baseline is already loaded
        pct=$((baseline * 100 / max_context))
        pct_prefix="~"
    fi

    [[ $pct -gt 100 ]] && pct=100

    bar=""
    for ((i=0; i<bar_width; i++)); do
        bar_start=$((i * 10))
        progress=$((pct - bar_start))
        if [[ $progress -ge 8 ]]; then
            bar+="${C_ACCENT}█${C_RESET}"
        elif [[ $progress -ge 3 ]]; then
            bar+="${C_ACCENT}▄${C_RESET}"
        else
            bar+="${C_BAR_EMPTY}░${C_RESET}"
        fi
    done

    ctx="${bar} ${C_GRAY}${pct_prefix}${pct}% of ${ctx_tag} tokens"
else
    # Transcript not available yet - show baseline estimate
    baseline=20000
    bar_width=10
    pct=$((baseline * 100 / max_context))
    [[ $pct -gt 100 ]] && pct=100

    bar=""
    for ((i=0; i<bar_width; i++)); do
        bar_start=$((i * 10))
        progress=$((pct - bar_start))
        if [[ $progress -ge 8 ]]; then
            bar+="${C_ACCENT}█${C_RESET}"
        elif [[ $progress -ge 3 ]]; then
            bar+="${C_ACCENT}▄${C_RESET}"
        else
            bar+="${C_BAR_EMPTY}░${C_RESET}"
        fi
    done

    ctx="${bar} ${C_GRAY}~${pct}% of ${ctx_tag} tokens"
fi

# Build output: Model | Dir | Branch (uncommitted) | Context
output="${C_ACCENT}${model}${C_GRAY} | 📁${dir}"
[[ -n "$branch" ]] && output+=" | 🔀${branch} ${git_status}"
output+=" | ${ctx}"

# When the prompt cache runs out (from the cache-nudge skill's installed hook; empty if not installed)
cache_seg=$(echo "$input" | "$HOME/.nvm/versions/node/v20.20.2/bin/node" "$HOME/.claude/hooks/claude-cache-nudge.mjs" statusline 2>/dev/null)
[[ -n "$cache_seg" ]] && output+=" | ⏳${cache_seg}"
output+="${C_RESET}"

printf '%b\n' "$output"

# Get user's last message (text only, not tool results, skip unhelpful messages)
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
    # Calculate visible length (without ANSI codes) - 10 chars for bar + content
    plain_output="${model} | 📁${dir}"
    [[ -n "$branch" ]] && plain_output+=" | 🔀${branch} ${git_status}"
    plain_output+=" | xxxxxxxxxx ${pct}% of ${ctx_tag} tokens"
    max_len=${#plain_output}
    last_user_msg=$(jq -rs '
        # Messages to skip (not useful as context)
        def is_unhelpful:
            startswith("[Request interrupted") or
            startswith("[Request cancelled") or
            startswith("<") or
            . == "";

        # Background-task notices, reminders and pasted-in notes are stored as "user" lines too;
        # they carry an origin or isMeta, or start with a tag. Show only what the person typed.
        [.[] | select(.type == "user") |
         select(.isMeta != true and .isCompactSummary != true and
                (.origin == null or .origin.kind == "human")) |
         select(.message.content | type == "string" or
                (type == "array" and any(.[]; .type == "text")))] |
        reverse |
        map(.message.content |
            if type == "string" then .
            else [.[] | select(.type == "text") | .text] | join(" ") end |
            gsub("\n"; " ") | gsub("  +"; " ")) |
        map(select(is_unhelpful | not)) |
        first // ""
    ' < "$transcript_path" 2>/dev/null)

    if [[ -n "$last_user_msg" ]]; then
        if [[ ${#last_user_msg} -gt $max_len ]]; then
            echo "💬 ${last_user_msg:0:$((max_len - 3))}..."
        else
            echo "💬 ${last_user_msg}"
        fi
    fi
fi
