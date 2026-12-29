"""Habla con el conector igual que lo hace Claude e imprime lo que responde."""
import json, subprocess, sys, time
from pathlib import Path
p = subprocess.Popen([sys.executable, str(Path(__file__).with_name("servidor.py"))], stdin=subprocess.PIPE, stdout=subprocess.PIPE, encoding="utf-8")
def pide(metodo, **k):
    t = time.time(); p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": metodo, "params": k}) + "\n"); p.stdin.flush()
    return json.loads(p.stdout.readline())["result"], round(time.time() - t, 1)
print(pide("initialize", protocolVersion="2025-06-18")[0]["serverInfo"], [h["name"] for h in pide("tools/list")[0]["tools"]])
for n, a in [("buscar_sentencias", {"consulta": "policía nacional amparo", "limite": 3}), ("buscar_sentencias", {"consulta": "desvinculación policía", "limite": 2}),
             ("buscar_sentencias", {"consulta": "SCJ-SS-25-0094"}), ("buscar_sentencias", {"consulta": "policía nacional", "tribunal": "SCJ, Tercera Sala", "ano_desde": 2024, "limite": 2}),
             ("buscar_leyes", {"consulta": "590-16"}), ("como_fallan", {"consulta": "tercera sala laboral", "limite": 1}), ("buscar_criterios", {"consulta": "policía", "limite": 1})]:
    r, t = pide("tools/call", name=n, arguments=a)
    print(f"\n### {n} {a}  ({t} s)\n" + " ".join(r["content"][0]["text"].split())[:1300])
p.stdin.close()
