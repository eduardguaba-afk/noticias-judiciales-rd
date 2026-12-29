import unittest
from datetime import datetime, timezone

import recolectar as r

HOY = datetime(2026, 12, 20, tzinfo=timezone.utc)
FILA = ('<tr><td><a href="/x">TC/1553/26</a></td><td>28-12-2026</td><td>TC-04-2026-0656</td><td>Relativo al recurso de revisi&#243;n '
        'constitucional de sentencia de amparo interpuesto por la Direcci&#243;n General de la Polic&#237;a Nacional</td></tr>')
CITA = "el plazo para interponer el recurso comienza a correr desde la notificación íntegra de la sentencia a la parte interesada"
OTRA = "la prueba indiciaria puede sustentar una condena siempre que los indicios sean plurales, concordantes y convergentes"


def nota(titulo, dom="diariolibre.com"):
    return r.noticia(titulo, "https://" + dom + "/a", "X", dom, "", HOY)


class Pruebas(unittest.TestCase):
    def test_lista_del_tribunal_constitucional(self):
        s, = r.lista_tc("<table>" + FILA + FILA.replace("28-12-2026", "28-12-2019") + "</table>")
        self.assertEqual((s["titulo"], s["tema"], s["publicada"][:10], s["policial"]), ("Sentencia TC/1553/26", "Amparo", "2026-12-28", True))
        self.assertTrue(s["url"].endswith("/tc155326/"))
        self.assertTrue(s["resumen"].startswith("Recurso de revisión"))

    def test_sumario(self):
        self.assertEqual(r.sumario_tc("<h3>Sumario</h3><p>Amparo: admite.</p><a>Mostrar PDF en otra</a>"), "Amparo: admite.")
        self.assertEqual(r.sumario_tc("<p>Sin nada</p>"), "")

    def test_criterios(self):
        t = (f"ÍNDICE GENERAL\n1. Administrativo; Plazo. 12. [...] {CITA}. Tercera Sala.\n31/07/2026........ 2\n"
             f"2. Prueba. 4.10. {OTRA}. Segunda Sala. 30/6/2026.....3")
        paginas = ["", f"SCJ-TS-26-0001 {CITA}.", f"SCJ-SS-26-0002 {OTRA}."]
        a, b = r.criterios(t, paginas, "https://x.do/a.pdf")
        self.assertEqual((a["titulo"], a["referencia"], a["url"][-7:], a["publicada"][:10]),
                         ("Administrativo, Plazo", "SCJ-TS-26-0001", "#page=2", "2026-07-31"))
        self.assertEqual((b["tema"], b["referencia"]), ("Prueba", "SCJ-SS-26-0002"))

    def test_no_publica_criterios_mezclados(self):
        t = f"ÍNDICE GENERAL\n1. Administrativo; Plazo. 12. {CITA} {OTRA}. Tercera Sala. 31/07/2026....1"
        self.assertEqual(list(r.criterios(t, [f"SCJ-TS-26-0001 {CITA}"])), [])

    def test_quita_encabezado_de_pagina(self):
        t = f"ÍNDICE GENERAL\n1. Casación; Plazo. 12. {CITA[:60]}\nAgosto\n{CITA[60:]}. Pleno. 31/07/2026....1"
        a, = r.criterios(t, [f"SCJ-PL-26-0001 {CITA}"])
        self.assertNotIn("Agosto", a["criterio"])

    def test_solo_noticias_judiciales_dominicanas(self):
        self.assertEqual(nota("Tribunal Constitucional anula resolución")["tema"], "Tribunal Constitucional")
        self.assertEqual(nota("Dictan prisión preventiva a dos imputados")["tema"], "Medidas de coerción")
        self.assertEqual(nota("Condenan a 30 años a hombre")["tema"], "Condenas y absoluciones")
        self.assertIsNone(nota("Leones ganan al Licey"))
        self.assertIsNone(nota("El Supremo valida la ley que reduce la condena de Bolsonaro"))
        self.assertIsNone(nota("Tribunal condena a exministro", "infobae.com"))
        self.assertIsNone(nota("Tribunal condena a dos", "facebook.com"))

    def test_policial(self):
        self.assertTrue(r.es_policial("Recurso de la Policía Nacional"))
        self.assertFalse(r.es_policial("Recurso del Ministerio de Interior y Policía"))


if __name__ == "__main__":
    unittest.main()
