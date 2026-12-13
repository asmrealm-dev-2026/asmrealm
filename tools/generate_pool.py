"""Run python tools/generate_levels.py. No third-party dependencies."""
from pathlib import Path
from random import Random
N=25
neighbors=[[j for j in range(N) if abs(i%5-j%5)+abs(i//5-j//5)==1] for i in range(N)]
examples=[(0,24,[5,6,13,16]),(3,21,[12,5,0,10]),(15,20,[0,13,22])]
def board(a,b,w):
    return tuple(2 if i==a else 3 if i==b else int(i in w) for i in range(N))
def canonical(t):
    # All eight symmetries, ignoring endpoint order.
    forms=[]
    for _ in range(4):
        for q in (t,tuple(t[i//5*5+4-i%5] for i in range(N))):
            forms.append(q)
            forms.append(tuple(5-v if v>1 else v for v in q))
        t=tuple(t[20-5*(i%5)+i//5] for i in range(N))
    return min(forms)
def solve(t):
    start,end=t.index(2),t.index(3)
    free={i for i,x in enumerate(t) if x!=1}
    size=len(free)
    answers=[]
    dead=late=0
    def visit(i,left,path,forks):
        nonlocal dead,late
        if len(answers)>1:return
        if not left:
            answers.append((path,forks))
            return
        opts=[j for j in neighbors[i] if j in left and (j!=end or len(left)==1)]
        if not opts:
            dead+=1
            late+=10*len(path)>=7*size
        for j in opts:visit(j,left-{j},path+[j],forks+int(len(opts)>1))
    visit(start,free-{start},[start],0)
    if len(answers)!=1:return
    path,forks=answers[0]
    return dead,late,forks,path
def main():
    rng=Random(36)
    seen=set()
    groups=[[],[],[]]
    targets=[35,40,25]
    for trial in range(8000):
        if trial<3:a,b,w=examples[trial]
        else:
            a=b=rng.randrange(N)
            w=set(range(N))-{a}
            for _ in range(rng.randint(12,22)):
                opts=[j for j in neighbors[b] if j in w]
                if not opts:break
                b=rng.choice(opts)
                w.remove(b)
            if len(w)>12:continue
        if (a+b)%2!=(24-len(w))%2:continue
        t=board(a,b,w)
        k=canonical(t)
        if k in seen:continue
        seen.add(k)
        result=solve(t)
        if not result:continue
        d,l,f,path=result
        tier=0 if d<=12 else 1 if d<=90 else 2
        if len(groups[tier])>=targets[tier]:continue
        if tier==0 and (f>3 or (f==0 and len(groups[0])>2)):continue
        if tier==1 and f<2:continue
        if tier==2 and (f<4 or l<30):continue
        groups[tier].append((d,l,f,t,path))
        if list(map(len,groups))==targets:break
    print(list(map(len,groups))); assert list(map(len,groups))==targets
    lines=['; Include once in section .data. 0 floor, 1 wall, 2 start, 3 finish.',
           '; Index i starts at levels + i*25. Rows top to bottom, columns left to right.',
           'PF_SIDE equ 5','PF_STRIDE equ PF_SIDE*PF_SIDE','levels:']
    ids=[]
    for name,group in zip(['easy','normal','hard'],groups):
        lines.append('pf_'+name+':')
        for d,l,f,t,path in sorted(group):
            ids.append(t)
            lines.append(f'; {len(ids):03} {name}')
            for r in range(0,N,5):lines.append('    db '+', '.join(map(str,t[r:r+5])))
        lines.append(f'PF_{name.upper()}_COUNT equ ($ - pf_{name}) / PF_STRIDE')
    lines.append('PF_COUNT equ ($ - levels) / PF_STRIDE')
    out=Path(__file__).resolve().parents[1]/'tools'/'pool.inc'
    out.parent.mkdir(exist_ok=True)
    out.write_text('\n'.join(lines)+'\n',encoding='ascii')
    print('Examples:',[ids.index(board(*e))+1 for e in examples])
    print('Dead ends:',[(min(x[0] for x in g),max(x[0] for x in g)) for g in groups])
if __name__=='__main__':main()
