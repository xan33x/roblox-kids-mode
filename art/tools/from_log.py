"""Собирает модели из журнала Studio: строки «<метка> имя байт i n кусок.»"""
import re,sys,glob,os
tag=sys.argv[1]
f=max(glob.glob(os.path.expanduser("~/Library/Logs/Roblox/*Studio*.log")),key=os.path.getmtime)
parts={}
for m in re.finditer(tag+r" (\w+) (\d+) (\d+) (\d+) ([A-Za-z0-9+/=]*)\.",open(f,errors="replace").read()):
    parts.setdefault((m[1],m[2],int(m[4])),{})[int(m[3])]=m[5]
with open(sys.argv[2],"w") as o:
    for (name,size,n),got in parts.items():
        print(name,size,f"{len(got)}/{n}")
        if len(got)==n: o.write(f"FILE {name} {size} "+"".join(got[i] for i in range(1,n+1))+"\n")
