import tempfile
import unittest
from datetime import date
from pathlib import Path
from unittest import mock

import archivo as a

VIEJA = ("Segunda Cámara\nSENTENCIA DEL 21 DE NOVIEMBRE DEL 2007, No. 65\nSentencia impugnada:\t\nCámara Penal de San Cristóbal, del 28 de julio del 2004.\n"
         "Materia:\t\nCorreccional.\nRecurrente:\t\nErubén Dusamé Dioni-\ncio Corporán.\nAbogada:\t\nDra. Ana Díaz.\nInterviniente:\nJuan Pérez y compartes.\n"
         "Dios, Patria y Libertad\nEn Nombre de la República, la Cámara Penal de la Suprema\nCorte de Justicia, regularmente")
NUEVA = ("REPÚBLICA DOMINICANA\nSUPREMA CORTE DE JUSTICIA\nExp. núm.: 2\nRecurrente: Dirección General de Impuestos Internos (DGII)\nRecurrido:  \n , SRL.\n\n"
         "Materia: Contencioso tributario\nDecisión: Casa\nAv. /\nSCJ-TS-25-1505\nEN NOMBRE DE LA REPÚBLICA\nLa Tercera Sala de la Suprema Corte de Justicia")
TSA = {"cod_Camara": 203, "desc_Materia": "CONTENCIOSO ADMINISTRATIVO", "recurrente": "JUAN PÉREZ", "recurrido": "POLICIA NACIONAL", "fecha": "2024-06-28T00:00:00",
       "numero_Sentencia": "0030-02-2024-SSEN-00492", "urlGuid": "https://sjdeposito.blob.core.windows.net/x.pdf"}


class Pruebas(unittest.TestCase):
    def test_boletin_antiguo(self):
        b = {"toc": [], "p": [""] + [VIEJA.replace("No. 65", f"No. {n}") for n in range(65, 71)]}
        s = list(a.leer_boletin(b, "2007-11"))
        self.assertEqual(len(s), 6)
        self.assertEqual(s[0], ["SCJ, Segunda Sala", "65", "2007-11-21", "Penal", "Erubén Dusamé Dionicio Corporán", "Juan Pérez y compartes", "", "#2"])

    def test_boletin_con_marcadores_y_partes_ocultas(self):
        toc = [[1, f"Sentencia Definitiva SCJ-TS-25-150{n} | Expediente No. 1 | Contencioso-administrativo | Recurso | Casa", 1] for n in range(6)]
        s = list(a.leer_boletin({"toc": toc + [[1, "Sentencia test2 | 1 | Civil | X | Y", 1]], "p": [NUEVA]}, "2025-05"))
        self.assertEqual(len(s), 6)
        self.assertEqual(s[5], ["SCJ, Tercera Sala", "SCJ-TS-25-1505", "2025-05", "Administrativo y tributario",
                                "Dirección General de Impuestos Internos (DGII)", "", "Casa", "#1"])

    def test_fechas(self):
        self.assertEqual(a.fecha_texto("1ro. DE SEPTIEMBRE DE 1995"), "1995-09-01")
        self.assertEqual(a.fecha_texto("treinta (30) de abril del 2025"), "2025-04-30")
        self.assertEqual(a.fecha_texto("sin fecha"), "")

    def test_tsa_no_enlaza_documentos_cerrados(self):
        f = a.fila_tsa(TSA)
        self.assertEqual(f, ["TSA, Primera Sala", "0030-02-2024-SSEN-00492", "2024-06-28", "Administrativo y tributario", "JUAN PÉREZ", "POLICIA NACIONAL",
                             "Contencioso administrativo", a.TSA])

    def test_actualizar_solo_anade_lo_nuevo(self):
        with tempfile.TemporaryDirectory() as t:
            c = Path(t)
            a.escribir_indice(c, a.guardar_archivo(c, [a.fila_tsa(TSA)]), ["https://a.do/1.pdf"])
            toc = [[1, f"Sentencia Definitiva SCJ-TS-25-150{n} | E | Penal | R | Casa", 1] for n in range(6)]
            with mock.patch.object(a, "tsa_del_mes", return_value=[TSA]), mock.patch.object(a, "bajar_boletin", return_value={"toc": toc, "p": [NUEVA]}) as bajar, \
                    mock.patch.object(a, "boletines_publicados", side_effect=lambda y: [("2025-05", "https://a.do/1.pdf"), ("2025-06", "https://a.do/2.pdf")] if y == 2025 else []):
                a.actualizar(c, date(2025, 12, 28))
                a.actualizar(c, date(2025, 12, 28))
            bajar.assert_called_once_with("https://a.do/2.pdf")
            r = a.leer_archivo(c)
            self.assertEqual(len(r), 7)
            self.assertIn("https://a.do/2.pdf#1", {f[7] for f in r.values()})


if __name__ == "__main__":
    unittest.main()
