import unittest
from unittest import mock

import servidor as s

SCJ = ["SCJ, Segunda Sala", "SCJ-SS-25-0094", "2025-01-31", "Penal", "Ana Peña", "Mariana Díaz", "Rechaza", "0#12"]
TSA = ["TSA, Primera Sala", "030-2024-SSEN-00409", "2024-05-02", "Administrativo y tributario", "", "", "Amparo. Policía", "@77"]
DATOS = {
    "archivo/indice.json": {"anos": [[2025, 1, "a"], [2024, 1, "b"]]},
    "archivo/2025.json": {"urls": ["https://x/b.pdf"], "filas": [SCJ]},
    "archivo/2024.json": {"urls": [], "filas": [TSA]},
    "juristeca/indice.json": {"grupos": [["penal-2025", "Penal 2025", [["penal-2025-03", 1, "c"]]]]},
    "juristeca/penal-2025-03.json": {"filas": [["Juzgado de Paz de Consuelo", "345-1", "2025-03-01", "Penal", "", "", "Pensión", "@88"]]},
    "noticias.json": {"noticias": [{"tipo": "sentencia", "medio": "Tribunal Constitucional", "titulo": "Sentencia TC/1553/26",
                                    "publicada": "2026-12-28T12:00", "resumen": "Recurso de la Policía Nacional", "url": "https://tc/1"}]},
}


class Pruebas(unittest.TestCase):
    def setUp(self):
        s._filas.clear()
        p = mock.patch.object(s, "leer", lambda ruta, huella=None: DATOS[ruta])
        p.start()
        self.addCleanup(p.stop)

    def numeros(self, *a, **k):
        return [x["numero"] for x in s.buscar_sentencias(*a, **k)["sentencias"]]

    def test_busca_sin_tildes_por_inicio_de_palabra_y_numero(self):
        self.assertEqual(self.numeros("policia"), ["TC/1553/26", "030-2024-SSEN-00409"])
        self.assertEqual(self.numeros("ana"), ["SCJ-SS-25-0094"])
        self.assertEqual(self.numeros("ariana"), [])
        self.assertEqual(self.numeros("SCJ-SS-25-0094"), ["SCJ-SS-25-0094"])
        self.assertEqual(self.numeros("tc/1553/26"), ["TC/1553/26"])

    def test_filtros_y_juzgados(self):
        self.assertEqual(self.numeros(tribunal="Suprema Corte de Justicia, Segunda Sala"), ["SCJ-SS-25-0094"])
        self.assertEqual(self.numeros("policía", tribunal="TSA"), ["030-2024-SSEN-00409"])
        self.assertEqual(self.numeros("policía", ano_desde=2026), ["TC/1553/26"])
        self.assertEqual(self.numeros("pensión"), [])
        self.assertEqual(self.numeros("pensión", incluir_juzgados=True), ["345-1"])

    def test_enlaces(self):
        e = [x["enlace"] for x in s.buscar_sentencias(ambito="a")["sentencias"]] + [s.buscar_sentencias("mariana")["sentencias"][0]["enlace"]]
        self.assertEqual(e, ["https://juristeca.edu.do/base/domenj/documents/77", "https://x/b.pdf#page=12"])

    def test_sin_resultados_orienta_y_vacio_avisa(self):
        self.assertIn("«ana» 1", s.buscar_sentencias("ana policía")["sugerencia"])
        self.assertTrue(s.atender({"method": "tools/call", "params": {"name": "buscar_sentencias", "arguments": {}}})["isError"])


if __name__ == "__main__":
    unittest.main()
