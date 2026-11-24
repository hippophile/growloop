#!/usr/bin/env python3
"""
growloop FTS5 index — makes all memory searchable via SQLite full-text search.
Rebuilt daily by self-improve.
"""
import sqlite3, json, glob, os, sys
from pathlib import Path
from datetime import datetime

sys.path.insert(0, str(Path(__file__).resolve().parent))
import config

MEMORY_DIR = config.MEMORY_DIR          # global tier
PROJECTS_ROOT = config.PROJECTS_ROOT    # per-project tiers
ARCHIVE_DIR = config.ARCHIVE_DIR
DB_PATH = config.DB_PATH

def build_index():
    conn = sqlite3.connect(DB_PATH)
    c = conn.cursor()

    # Create FTS5 table for memory files
    c.executescript('''
        DROP TABLE IF EXISTS memory_fts;
        DROP TABLE IF EXISTS git_fts;
        DROP TABLE IF EXISTS memory_files;
        DROP TABLE IF EXISTS git_archive;

        CREATE TABLE memory_files (
            id INTEGER PRIMARY KEY,
            name TEXT,
            type TEXT,
            content TEXT,
            updated TEXT
        );

        CREATE VIRTUAL TABLE memory_fts USING fts5(
            name, type, content,
            content=memory_files,
            content_rowid=id
        );

        CREATE TABLE git_archive (
            id INTEGER PRIMARY KEY,
            timestamp TEXT,
            project TEXT,
            hash TEXT,
            message TEXT,
            files_changed TEXT
        );

        CREATE VIRTUAL TABLE git_fts USING fts5(
            project, message, files_changed,
            content=git_archive,
            content_rowid=id
        );
    ''')

    # Index ALL memory dirs — the global tier plus every per-project one.
    for f in sorted(PROJECTS_ROOT.glob('*/memory/*.md')):
        if f.name == 'MEMORY.md':
            continue
        content = f.read_text()
        # Extract type from frontmatter
        ftype = 'unknown'
        for line in content.splitlines():
            if 'type:' in line:
                ftype = line.split('type:')[-1].strip()
                break
        project = f.parent.parent.name
        name = f.stem if f.parent == MEMORY_DIR else f'{project}/{f.stem}'
        c.execute('INSERT INTO memory_files (name, type, content, updated) VALUES (?,?,?,?)',
                  (name, ftype, content, datetime.fromtimestamp(f.stat().st_mtime).isoformat()))

    c.execute('INSERT INTO memory_fts(memory_fts) VALUES("rebuild")')

    # Index git archive
    for jsonl in sorted(ARCHIVE_DIR.glob('*.jsonl'))[-30:]:  # last 30 days
        with open(jsonl) as f:
            for line in f:
                try:
                    e = json.loads(line)
                    if e.get('type') == 'commit':
                        c.execute('INSERT INTO git_archive (timestamp,project,hash,message,files_changed) VALUES (?,?,?,?,?)',
                                  (e.get('timestamp',''), e.get('project',''), e.get('hash',''),
                                   e.get('message',''), ','.join(e.get('files_changed',[]))))
                except: pass

    c.execute('INSERT INTO git_fts(git_fts) VALUES("rebuild")')
    conn.commit()
    conn.close()
    print(f"Index built: {DB_PATH}")

def search(query, limit=5):
    """Search memory and git archive."""
    conn = sqlite3.connect(DB_PATH)
    c = conn.cursor()
    results = []

    try:
        # Search memory files
        c.execute('''
            SELECT m.name, m.type, snippet(memory_fts, 2, ">>", "<<", "...", 20)
            FROM memory_fts
            JOIN memory_files m ON memory_fts.rowid = m.id
            WHERE memory_fts MATCH ?
            ORDER BY rank LIMIT ?
        ''', (query, limit))
        for row in c.fetchall():
            results.append({'source': 'memory', 'name': row[0], 'type': row[1], 'snippet': row[2]})

        # Search git archive
        c.execute('''
            SELECT g.project, g.message, g.timestamp
            FROM git_fts
            JOIN git_archive g ON git_fts.rowid = g.id
            WHERE git_fts MATCH ?
            ORDER BY rank LIMIT ?
        ''', (query, limit))
        for row in c.fetchall():
            results.append({'source': 'git', 'project': row[0], 'message': row[1], 'timestamp': row[2]})
    except Exception as e:
        print(f"Search error: {e}")

    conn.close()
    return results

if __name__ == '__main__':
    import sys
    if len(sys.argv) > 1 and sys.argv[1] == 'search':
        query = ' '.join(sys.argv[2:])
        results = search(query)
        for r in results:
            if r['source'] == 'memory':
                print(f"[memory/{r['type']}] {r['name']}: {r['snippet']}")
            else:
                print(f"[git/{r['project']}] {r['message'][:80]} ({r['timestamp'][:10]})")
    else:
        build_index()
