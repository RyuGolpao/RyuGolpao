# Civil 3D – Rotinas LISP e Scripts Dynamo

Rotinas de automação que eu uso no dia a dia com **Autodesk Civil 3D 2024** em projetos rodoviários (topografia, superfícies, quantitativos).

Autor: **Vinicius (RyuGolpao)** · Projetista Técnico · YouTube: [@GolpaoDev](https://www.youtube.com/@GolpaoDev)

---

## 📂 Conteúdo

| Arquivo | Tipo | Comando | O que faz |
|---|---|---|---|
| [`lisp/HIDRO_TEXT.lsp`](lisp/HIDRO_TEXT.lsp) | AutoLISP | `HIDRO` | Lê a **3D Surface Area** de uma superfície e escreve um MText `Área Hidro = XXXX,XX m²` na layer `_Text` |
| [`lisp/HIDROEST_CRIAR_v4_5.lsp`](lisp/HIDROEST_CRIAR_v4_5.lsp) | AutoLISP + ActiveX | `HIDROEST` | Cria uma superfície TIN a partir de polilinhas 3D (Standard Breaklines), nomeada pelas estacas do alinhamento |
| [`dynamo/nota_servico_cogo_points.py`](dynamo/nota_servico_cogo_points.py) | Python (Dynamo) | — | Lê o CSV da nota de serviço e cria COGO Points por estaca + offset com a cota do CSV |

---

## 🔹 HIDRO — Texto de Área Hidro

**Fluxo:**
1. Seleciona a superfície do Civil 3D
2. Informa a altura do texto (lembra o último valor usado; padrão 2,5)
3. Clica no local do texto
4. Aponta a direção — o texto nunca fica de cabeça pra baixo (estilo `TORIENT`)

**Resultado:** MText na layer `_Text` (criada automaticamente se não existir), com o valor completo em 2 casas decimais e vírgula como separador.

---

## 🔹 HIDROEST — Criar superfície hidrográfica

**Fluxo:**
1. Seleciona as polilinhas 3D
2. A rotina projeta todos os vértices no alinhamento e pega a menor e a maior estaca
3. Cria a superfície TIN com:
   - **Nome:** `SUPERFICIE-HIDRO_EST-<estaca inicial>-<estaca final>` (estação ÷ 20)
   - **Estilo:** `TRI_PTO_BRD`
   - **Layer:** `_Superficies`
   - **Breaklines:** Standard (mid-ordinate 0,1)
4. Faz o `Rebuild` e manda as polilinhas para frente (`DRAWORDER > Front`)

**Configuração:** no início do arquivo, troque o nome do alinhamento:
```lisp
(setq *HIDROEST-ALIGNMENT-NAME* "ALINHAMENTO PL")
```

> Usa o ProgID `13.6` (Civil 3D 2024). Para outras versões, altere `hidro:get-c3d-version`.

---

## 🔹 Nota de Serviço → COGO Points (Dynamo)

Script para um nó **Python Script** do Dynamo for Civil 3D.

**Entradas do nó:**
| IN | Descrição | Padrão |
|---|---|---|
| `IN[0]` | Caminho do CSV | caminho definido no script |
| `IN[1]` | Nome do alinhamento | `ALINHAMENTO_T3` |
| `IN[2]` | Prefixo da descrição | `NS` |

**CSV esperado** (separador `;` ou `,`, detectado automaticamente):
```
Estaca;PTO;Lado;Dist;Cota
10660;1;D;3,50;512,348
10660;2;E;3,50;512,301
```
- `Lado`: `D` = direita (offset +), `E` = esquerda (offset −)
- 1 estaca = 20 m (ajuste `ESTACA_METROS` se precisar)

**Saída:** `OUT = (pontos criados, lista de erros)` — linhas fora do trecho do alinhamento aparecem na lista de erros em vez de travar o script.

---

## ⚙️ Como carregar os LISPs

1. No Civil 3D, digite `APPLOAD`
2. Selecione o `.lsp` e clique em **Load**
3. Digite o comando (`HIDRO` ou `HIDROEST`)

Para carregar sempre ao abrir o Civil 3D, adicione o arquivo em **Startup Suite** (dentro do `APPLOAD`).

## 📋 Requisitos

- Autodesk Civil 3D 2024 (Windows)
- ActiveX/COM habilitado (padrão)
- Dynamo for Civil 3D (para o script Python)
