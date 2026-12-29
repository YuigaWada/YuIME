from pathlib import Path
import sqlite3, array, os

os.chdir('.build/data')
Path('lex.tmp').unlink(missing_ok=True)
db = sqlite3.connect('lex.tmp')
db.executescript("""
PRAGMA journal_mode=OFF;
PRAGMA synchronous=OFF;
CREATE TABLE lex(k TEXT,c INTEGER,l INTEGER,r INTEGER,v TEXT,
 PRIMARY KEY(k,c,l,r,v)) WITHOUT ROWID;
""")
def records(path):
    for line in path.open():
        k,l,r,c,v,*_ = line.rstrip('\n').split('\t')
        yield k,int(c),int(l),int(r),v
for p in sorted(Path('.').glob('dictionary??.txt')):
    db.executemany('INSERT OR IGNORE INTO lex VALUES(?,?,?,?,?)', records(p))
db.commit()
db.close()
with open('connection_single_column.txt') as f:
    n = int(next(f))
    costs = array.array('H', (int(line) for line in f))
    assert len(costs)==n*n
    with open('costs.bin','wb') as out:
        array.array('H',[n]).tofile(out)
        costs.tofile(out)
os.replace('lex.tmp','lex.db')
