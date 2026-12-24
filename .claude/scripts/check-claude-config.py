#!/usr/bin/env python3
"""SessionStart hook: catch Claude Code settings that contradict each other.

Reads the four settings files (user, user-local, project, project-local) plus this
process's environment (which carries what the shell profile exported), and checks a
short list of rules. Prints nothing when all is well; prints an instruction to ask
the person when something contradicts; prints a loud CONFIG-CHECK-FAILED line when it
could not run. Always exits 0 so the output reaches the session.

Rules (add one function per real contradiction seen, not speculative ones):
  1. 1M context is turned off, but an auto-compact window above 200k is set.
  2. CLAUDE_CODE_AUTO_COMPACT_WINDOW and autoCompactWindow disagree (the env var wins
     silently). Different values across settings layers alone are normal and not flagged.

The user config folder is $CLAUDE_CONFIG_DIR if set (e.g. claude-studio), else ~/.claude.
Log: <config folder>/state/config-check.log, one `ev=` line per run.
Test: check-claude-config.py --config-dir <dir>/.claude --project <dir>  (fixture folders).
"""
import argparse
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

STANDARD_WINDOW = 200_000
TRUTHY = {"1", "true", "yes", "on"}


def log(config_dir, ev, **kv):
    try:
        p = Path(config_dir) / "state" / "config-check.log"
        p.parent.mkdir(parents=True, exist_ok=True)
        ts = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        fields = " ".join(f"{k}={v}" for k, v in kv.items())
        with p.open("a") as f:
            f.write(f"{ts} pid={os.getpid()} ev={ev} {fields}\n")
    except OSError:
        pass  # logging must never hide the check's own output


def load_layers(config_dir, project):
    """Return [(label, path, dict)] for each settings file that exists."""
    candidates = [
        ("user", Path(config_dir) / "settings.json"),
        ("user-local", Path(config_dir) / "settings.local.json"),
    ]
    if project:
        candidates += [
            ("project", Path(project) / ".claude" / "settings.json"),
            ("project-local", Path(project) / ".claude" / "settings.local.json"),
        ]
    layers, seen = [], set()
    for label, path in candidates:
        if not path.exists():
            continue
        real = path.resolve()
        if real in seen:  # ~/.claude/settings.json may be the project's file via symlink
            continue
        seen.add(real)
        with path.open() as f:
            layers.append((label, str(path), json.load(f)))  # bad JSON raises: reported loud
    return layers


def sources_for(layers, shell_env, env_key=None, setting_key=None):
    """Every place a value is given: [(where, value)]."""
    out = []
    if env_key and env_key in shell_env:
        out.append((f"shell environment (zshrc or the terminal) {env_key}", shell_env[env_key]))
    for label, path, data in layers:
        if env_key and env_key in (data.get("env") or {}):
            out.append((f"{path} env.{env_key}", data["env"][env_key]))
        if setting_key and setting_key in data:
            out.append((f"{path} {setting_key}", data[setting_key]))
    return out


def rule_1m_off_with_big_window(layers, shell_env):
    off = [(w, v) for w, v in sources_for(layers, shell_env, env_key="CLAUDE_CODE_DISABLE_1M_CONTEXT")
           if str(v).strip().lower() in TRUTHY]
    if not off:
        return []
    windows = sources_for(layers, shell_env, env_key="CLAUDE_CODE_AUTO_COMPACT_WINDOW",
                          setting_key="autoCompactWindow")
    big = [(w, v) for w, v in windows if str(v).isdigit() and int(v) > STANDARD_WINDOW]
    if not big:
        return []
    return [(
        "1M context is turned off, but the auto-compact window is set above 200k",
        off + big,
        "With 1M off the model has a 200k window, so the bigger auto-compact value is "
        "silently capped. Either remove CLAUDE_CODE_DISABLE_1M_CONTEXT or lower the window to 200000 or less.",
    )]


def rule_env_overrides_setting(layers, shell_env):
    """The auto-compact env var silently beats every autoCompactWindow key.

    A project file giving a different autoCompactWindow than the user file is normal
    layering and is not flagged; only env var vs settings key disagreeing is.
    """
    env_src = sources_for(layers, shell_env, env_key="CLAUDE_CODE_AUTO_COMPACT_WINDOW")
    key_src = sources_for(layers, shell_env, setting_key="autoCompactWindow")
    if not env_src or not key_src:
        return []
    key_vals = {str(v) for _, v in key_src}
    # The settings env block is copied into the process env; a shell entry equal to a
    # settings env entry is that copy, not a second source.
    file_env_vals = {str(v) for w, v in env_src if not w.startswith("shell")}
    env_src = [(w, v) for w, v in env_src if not (w.startswith("shell") and str(v) in file_env_vals)]
    if {str(v) for _, v in env_src} <= key_vals and len(key_vals) == 1:
        return []
    return [(
        "The auto-compact window is set both as an environment variable and as a settings key, with different values",
        env_src + key_src,
        "The environment variable wins without warning. Remove CLAUDE_CODE_AUTO_COMPACT_WINDOW "
        "and keep autoCompactWindow in settings.",
    )]


RULES = [rule_1m_off_with_big_window, rule_env_overrides_setting]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--config-dir",
                    default=os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"))
    ap.add_argument("--project", default=os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd())
    args = ap.parse_args()

    try:
        layers = load_layers(args.config_dir, args.project)
        findings = [f for rule in RULES for f in rule(layers, dict(os.environ))]
    except Exception as e:  # noqa: BLE001 — any failure must be loud, never a silent pass
        msg = f"{type(e).__name__}: {e}"
        log(args.config_dir, "config_check_error", msg=json.dumps(msg))
        print(f"CONFIG-CHECK-FAILED: the Claude settings contradiction check could not run ({msg}). "
              f"Tell the person in one line, and fix the file or the script "
              f"(~/.claude/scripts/check-claude-config.py).")
        return 0

    log(args.config_dir, "config_check", layers=len(layers), findings=len(findings))
    if not findings:
        return 0

    print("Claude Code settings contradict each other. Before other work, use AskUserQuestion "
          "to ask the person whether to fix this now or leave it for this session. Say what each "
          "choice costs, and name the file and line you would change.\n")
    for i, (title, where, fix) in enumerate(findings, 1):
        print(f"{i}. {title}")
        for w, v in where:
            print(f"   - {w} = {v}")
        print(f"   Fix: {fix}\n")
    print("A change to the shell profile only reaches new terminals; a change to settings "
          "reaches new sessions.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
