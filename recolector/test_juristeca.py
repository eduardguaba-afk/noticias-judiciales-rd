import unittest

import juristeca as j

X = [813634, "t", "04/12/2026", ["Civil"], "Suprema Corte de Justicia", "Primera Sala", "Ana R.", "Rechaza", "Demanda", "0768-2026", "2024-1", "Distrito Nacional"]


class Pruebas(unittest.TestCase):
    def test_fila(self):
        self.assertEqual(j.fila(X), ["SCJ, Primera Sala", "0768-2026", "2026-12-04", "Civil y comercial", "", "", "Demanda. Rechaza. Juez: Ana R. Exp. 2024-1", "@813634"])
        self.assertIsNone(j.fila(X[:2] + [None] + X[3:]))

    def test_fallos_no_atribuye_colegiados_ni_muestras_pequenas(self):
        r = j.fallos([X] * 30 + [X[:6] + ["Ana R., Luis P."] + X[7:]] * 5 + [X[:6] + ["Eva"] + X[7:]] * 3)
        self.assertEqual(r["salas"], [["Suprema Corte de Justicia, Primera Sala", "Civil", 38, {"Rechaza": 38}]])
        self.assertEqual([x[0] for x in r["jueces"]], ["Ana R"])


if __name__ == "__main__":
    unittest.main()
