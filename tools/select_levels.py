from pathlib import Path
from functools import lru_cache
from generate_pool import main, solve, canonical
main()
root=Path(__file__).resolve().parents[1]
def read(file):
    return [int(v) for line in file.read_text().splitlines() if line.strip().startswith('db ') for v in line.strip()[3:].split(',')]
pool=read(root/'tools/pool.inc')
ids=[1,2,5,9,13,17,21,26,30,35,36,40,44,48,52,56,60,64,67,75,76,79,82,85,88,91,94,96,97,100]
lines=['; PathFill: include once in section .data. 0 = wall, 1 = start, max = goal.',
       '; Each byte on the path stores its 1-based step. Rows run left to right.',
       'PF_SIDE equ 5','PF_STRIDE equ PF_SIDE * PF_SIDE','PF_PER_TIER equ 10','pf_levels:']
for n,k in enumerate(ids):
    t=pool[25*k-25:25*k]
    dead,late,forks,path=solve(t)
    grid=[0]*25
    for step,p in enumerate(path,1):grid[p]=step
    lines.append(f"; Level {n+1:02d} {['Easy','Normal','Hard'][n//10]} | pool {k:03d} | dead ends {dead}")
    for i in range(0,25,5):lines.append('    db '+', '.join(f'{v:2d}' for v in grid[i:i+5]))
lines.append('PF_COUNT equ ($ - pf_levels) / PF_STRIDE')
out=root/'include/levels.inc'
out.write_text('\n'.join(lines)+'\n',encoding='ascii')
raw=read(out)
assert len(raw)==750
seen=set()
def adjacent(i,j):return abs(i%5-j%5)+abs(i//5-j//5)==1
for n,k in enumerate(ids):
    t=pool[25*k-25:25*k]
    g=raw[n*25:n*25+25]
    assert canonical(tuple(t)) not in seen
    seen.add(canonical(tuple(t)))
    assert sorted(filter(bool,g))==list(range(1,max(g)+1))
    assert [1 if x==0 else 2 if x==1 else 3 if x==max(g) else 0 for x in g]==t
    assert all(adjacent(g.index(v),g.index(v+1)) for v in range(1,max(g)))
    # Independent reverse search. Ignore step numbers except the endpoints.
    @lru_cache(None)
    def count(i,left):
        if i==g.index(1):return int(not left)
        return sum(count(j,left^(1<<j)) for j in range(25) if left>>j&1 and adjacent(i,j))
    assert count(g.index(max(g)),sum(1<<j for j,v in enumerate(g) if 0<v<max(g)))==1
print('Verified 30 distinct, unique solutions and 750 bytes.')
