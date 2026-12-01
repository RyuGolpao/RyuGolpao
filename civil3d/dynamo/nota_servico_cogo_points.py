# -*- coding: utf-8 -*-
# ============================================================
# Script Dynamo (Python Script node) - Civil 3D 2024
#
# Objetivo:
#   Ler o CSV da nota de servico (Estaca, PTO, Lado, Dist, Cota)
#   Para cada linha, localizar o ponto no alinhamento (estaca + offset)
#   e criar um COGO Point nesse local, com a cota (Z) do CSV.
#
# ============================================================

import clr
import csv

clr.AddReference('AcMgd')
clr.AddReference('AcCoreMgd')
clr.AddReference('AeccDbMgd')

from Autodesk.AutoCAD.ApplicationServices import Application
from Autodesk.AutoCAD.DatabaseServices import OpenMode
from Autodesk.AutoCAD.Geometry import Point3d
from Autodesk.Civil.ApplicationServices import CivilDocument
from Autodesk.Civil.DatabaseServices import Alignment

CSV_PATH_PADRAO = r"C:\Users\PC015\Desktop\nota_de_servico_10660.csv"
ALINHAMENTO_PADRAO = "ALINHAMENTO_T3"
PREFIXO_PADRAO = "NS"

# Convencao da nota de servico: 1 estaca = 20 m de estacao.
# Ajuste aqui se algum CSV usar outra convencao (ex.: estacao ja em metros -> 1.0).
ESTACA_METROS = 20.0

csvPath = IN[0] if len(IN) > 0 and IN[0] else CSV_PATH_PADRAO
alignmentName = IN[1] if len(IN) > 1 and IN[1] else ALINHAMENTO_PADRAO
descPrefix = IN[2] if len(IN) > 2 and IN[2] else PREFIXO_PADRAO

rows = []
readErrors = []

try:
    with open(csvPath, 'r', encoding='utf-8-sig') as f:
        sample = f.readline()
        f.seek(0)
        delimiter = ';' if sample.count(';') > sample.count(',') else ','
        reader = csv.DictReader(f, delimiter=delimiter)
        for r in reader:
            rows.append(r)
except TypeError:
    with open(csvPath, 'r') as f:
        sample = f.readline()
        f.seek(0)
        delimiter = ';' if sample.count(';') > sample.count(',') else ','
        reader = csv.DictReader(f, delimiter=delimiter)
        for r in reader:
            rows.append(r)
except Exception as e:
    readErrors.append("Falha ao ler CSV: " + str(e))

doc = Application.DocumentManager.MdiActiveDocument
db = doc.Database

createdPoints = []
errors = list(readErrors)

def to_float(value):
    return float(str(value).strip().replace(',', '.'))

def get_col(row, name):
    for k in row:
        if k.strip().lower() == name.lower():
            return row[k]
    return None

def point_xy(align, station, offset):
    res = align.PointLocation(station, offset, 0.0, 0.0)
    if res is None:
        raise RuntimeError("PointLocation retornou None (confira o engine Python do node)")
    if len(res) >= 3:
        return float(res[1]), float(res[2])
    return float(res[0]), float(res[1])

with doc.LockDocument():
    with db.TransactionManager.StartTransaction() as t:

        civilDoc = CivilDocument.GetCivilDocument(db)

        alignment = None
        for alId in civilDoc.GetAlignmentIds():
            alObj = t.GetObject(alId, OpenMode.ForRead)
            if alObj.Name == alignmentName:
                alignment = alObj
                break

        if alignment is None:
            errors.append("Alinhamento '" + str(alignmentName) + "' nao encontrado no desenho. Confira o nome exato no Prospector.")
        else:
            cogoPoints = civilDoc.CogoPoints
            startSt = alignment.StartingStation
            endSt = alignment.EndingStation

            for r in rows:
                linha_id = ""
                try:
                    estaca = to_float(get_col(r, 'Estaca'))
                    pto = str(get_col(r, 'PTO') or '').strip()
                    lado = str(get_col(r, 'Lado') or 'D').strip().upper()
                    dist = to_float(get_col(r, 'Dist'))
                    cota = to_float(get_col(r, 'Cota'))
                    linha_id = "Estaca %s / PTO %s" % (get_col(r, 'Estaca'), pto)

                    offset = dist if lado == 'D' else -dist

                    # converte estaca para estacao em metros antes de usar no alinhamento
                    station_m = estaca * ESTACA_METROS

                    if station_m < startSt or station_m > endSt:
                        errors.append("%s -> estacao %.3f m (estaca %.0f x %.1f) fora do trecho (%.3f a %.3f)" % (linha_id, station_m, estaca, ESTACA_METROS, startSt, endSt))
                        continue

                    easting, northing = point_xy(alignment, station_m, offset)
                    finalPt = Point3d(easting, northing, cota)

                    pointId = cogoPoints.Add(finalPt, True)
                    cogoPt = t.GetObject(pointId, OpenMode.ForWrite)

                    if estaca == int(estaca):
                        estacaTxt = str(int(estaca))
                    else:
                        estacaTxt = str(estaca)

                    cogoPt.RawDescription = descPrefix + "_PTO" + pto

                    createdPoints.append(pointId)

                except Exception as e:
                    if not linha_id:
                        linha_id = str(r)
                    errors.append(linha_id + " -> erro: " + str(e))

        t.Commit()

OUT = (createdPoints, errors)