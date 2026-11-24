"""growloop shared config — every path and model id resolves from env, with
portable defaults. Nothing here may be hardcoded to one machine or one user.

Env overrides:
  GROWLOOP_HOME        default ~/.growloop
  GROWLOOP_WORKSPACE   dir whose Claude project slug holds global memory (default ~/Desktop)
  GROWLOOP_MEMORY_DIR  explicit override; wins over GROWLOOP_WORKSPACE
  GROWLOOP_MODEL       cheap/bulk model      (default claude-haiku-4-5)
  GROWLOOP_MODEL_HEAVY reasoning model       (default claude-sonnet-5)
  CLAUDE_BIN           claude executable     (default: first on PATH)
"""
import os
import shutil
from pathlib import Path

HOME = Path.home()
CLAUDE_DIR = Path(os.environ.get('CLAUDE_CONFIG_DIR') or HOME / '.claude')
PROJECTS_ROOT = CLAUDE_DIR / 'projects'
GROWLOOP_HOME = Path(os.environ.get('GROWLOOP_HOME') or HOME / '.growloop')

ARCHIVE_DIR = GROWLOOP_HOME / 'archive'
DB_PATH = GROWLOOP_HOME / 'memory.db'
SCRIPTS_DIR = Path(__file__).resolve().parent
CLAUDE_MD = CLAUDE_DIR / 'CLAUDE.md'


def project_slug(path) -> str:
    """Claude Code's on-disk project dir name: absolute path, '/' -> '-'."""
    return str(Path(path).expanduser().resolve()).replace('/', '-')


def _memory_dir() -> Path:
    explicit = os.environ.get('GROWLOOP_MEMORY_DIR')
    if explicit:
        return Path(explicit).expanduser()
    workspace = os.environ.get('GROWLOOP_WORKSPACE') or HOME / 'Desktop'
    return PROJECTS_ROOT / project_slug(workspace) / 'memory'


MEMORY_DIR = _memory_dir()

MODEL = os.environ.get('GROWLOOP_MODEL', 'claude-haiku-4-5')
MODEL_HEAVY = os.environ.get('GROWLOOP_MODEL_HEAVY', 'claude-sonnet-5')
def _claude_bin() -> str:
    # cron runs with a minimal PATH, so which() alone is not enough — fall back
    # to the usual install locations before giving up on a bare name.
    if os.environ.get('CLAUDE_BIN'):
        return os.environ['CLAUDE_BIN']
    found = shutil.which('claude')
    if found:
        return found
    for c in (HOME / '.local/bin/claude', Path('/usr/local/bin/claude'), Path('/usr/bin/claude')):
        if c.is_file() and os.access(c, os.X_OK):
            return str(c)
    return 'claude'


CLAUDE_BIN = _claude_bin()


def claude_cmd(prompt, model=MODEL):
    return [CLAUDE_BIN, '--model', model, '--print', prompt]


if __name__ == '__main__':
    for k in ('CLAUDE_DIR', 'GROWLOOP_HOME', 'MEMORY_DIR', 'ARCHIVE_DIR', 'DB_PATH',
              'MODEL', 'MODEL_HEAVY', 'CLAUDE_BIN'):
        print(f'{k:16} {globals()[k]}')
    assert MEMORY_DIR.name == 'memory', MEMORY_DIR
    assert project_slug('/home/x/Desktop') == '-home-x-Desktop'
    assert Path(CLAUDE_BIN).name == 'claude', CLAUDE_BIN
    print('\nself-check OK')
