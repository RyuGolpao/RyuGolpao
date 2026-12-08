# Civil 3D – Rotinas LISP e Scripts Dynamo

Rotinas de automação que eu uso no dia a dia com **Autodesk Civil 3D 2024** em projetos rodoviários (topografia, superfícies, quantitativos).

Autor: **Vinicius (RyuGolpao)** · Projetista Técnico · YouTube: [@GolpaoDev](https://www.youtube.com/@GolpaoDev)

---

## 📂 Estrutura

```
civil3d/
├── lisp/       rotinas AutoLISP (carregar com APPLOAD)
├── batch/      .bat que rodam os LISPs em lote pelo accoreconsole
├── scripts/    .scr de exemplo (os .bat geram esses scripts sozinhos)
└── dynamo/     scripts Python para o Dynamo for Civil 3D
```

## 📋 Conteúdo

### Rotinas de desenho

| Arquivo | Tipo | Comando | O que faz |
|---|---|---|---|
| [`lisp/HIDRO_TEXT.lsp`](lisp/HIDRO_TEXT.lsp) | AutoLISP | `HIDRO` | Lê a **3D Surface Area** de uma superfície e escreve um MText `Área Hidro = XXXX,XX m²` na layer `_Text` |
| [`lisp/HIDROEST_CRIAR_v4_5.lsp`](lisp/HIDROEST_CRIAR_v4_5.lsp) | AutoLISP + ActiveX | `HIDROEST` | Cria uma superfície TIN a partir de polilinhas 3D (Standard Breaklines), nomeada pelas estacas do alinhamento |
| [`dynamo/nota_servico_cogo_points.py`](dynamo/nota_servico_cogo_points.py) | Python (Dynamo) | — | Lê o CSV da nota de serviço e cria COGO Points por estaca + offset com a cota do CSV |

### Processamento em lote (vários DWGs de uma vez)

| Arquivo | Tipo | Comando | O que faz |
|---|---|---|---|
| [`lisp/datum_sad69_to_sirgas2000.lsp`](lisp/datum_sad69_to_sirgas2000.lsp) | AutoLISP | `SAD2SIRGAS` | Translada (e opcionalmente gira) o Model Space de SAD69 para SIRGAS 2000 com o deslocamento do ProGriD, e corrige as viewports |
| [`batch/batch_sad69_to_sirgas2000.bat`](batch/batch_sad69_to_sirgas2000.bat) | Batch | — | Roda a conversão acima em todos os DWGs de uma pasta |
| [`lisp/xref_template_attach.lsp`](lisp/xref_template_attach.lsp) | AutoLISP + Map | `ANEXARTEMPLATE` | Anexa um DWG template (ortofoto/base) como XREF Overlay e define o sistema de coordenadas |
| [`batch/batch_xref_template_attach.bat`](batch/batch_xref_template_attach.bat) | Batch | — | Anexa o template em todos os DWGs de uma pasta |
| [`batch/batch_visretain_reset.bat`](batch/batch_visretain_reset.bat) | Batch | — | Define `VISRETAIN = 0` em todos os DWGs de uma pasta e gera log |
| [`lisp/batch_publish_pdf_layout.lsp`](lisp/batch_publish_pdf_layout.lsp) | AutoLISP + ActiveX | `PDFLAYOUT1` | Gera um PDF do `Layout1` de cada DWG da pasta (Publish), sem abrir os desenhos |
| [`lisp/batch_layer_lineweight.lsp`](lisp/batch_layer_lineweight.lsp) | AutoLISP + ObjectDBX | `TROCALW` | Troca o lineweight de uma layer em todos os DWGs da pasta, sem abrir os desenhos |
| [`scripts/*.scr`](scripts/) | Script AutoCAD | — | Exemplos dos scripts que os `.bat` geram (para rodar na mão) |

> ⚠️ Todas as rotinas em lote **salvam por cima dos arquivos**. Rode em cópias ou faça backup da pasta antes.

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

## 🔹 SAD2SIRGAS — Conversão de datum SAD69 → SIRGAS 2000

**Arquivos:** [`lisp/datum_sad69_to_sirgas2000.lsp`](lisp/datum_sad69_to_sirgas2000.lsp) · [`batch/batch_sad69_to_sirgas2000.bat`](batch/batch_sad69_to_sirgas2000.bat) · [`scripts/sad69_to_sirgas2000.scr`](scripts/sad69_to_sirgas2000.scr)

Desenhos antigos em **SAD69** precisam ser levados para **SIRGAS 2000**. Dentro de uma mesma zona UTM, numa área pequena, a diferença é praticamente uma translação. O deslocamento `dE`, `dN` é calculado no **ProGriD do IBGE** e a rotina move o desenho inteiro.

**O que cada parte do LISP faz:**

| Parte | Função |
|---|---|
| `*SAD2SIRGAS-PULA-XREF*` | Quando `T`, as XREFs **não** são movidas (cada arquivo referenciado deve ser convertido por si, senão o deslocamento é aplicado duas vezes) |
| `(sad2sirgas dE dN)` | Atalho: só translação, sem rotação |
| `(sad2sirgas-rot dE dN ang bx by)` | Função principal. Gira `ang` graus em torno de `bx,by` e depois translada |
| Passo 1 – camadas | Guarda o estado de cada layer e **descongela/destrava** todas, para o `MOVE` pegar tudo |
| Passo 2 – seleção | `ssget "_X"` com filtro `410 = Model` → tudo que está no Model Space |
| Passo 3 – XREFs | Tira da seleção os `INSERT` cujo bloco tem o bit 4 (XREF) |
| Passo 4 – mover | `ROTATE` (se houver ângulo) e `MOVE` de `0,0` para `dE,dN` |
| Passo 5 – viewports | Recalcula o *view target* (código DXF 17) de cada viewport dos layouts para continuar mostrando a mesma região |
| Passo 6 – restaurar | Volta cada layer ao estado original e restaura `OSMODE`, `CMDECHO`, `AUNITS`, `ANGDIR` |
| `c:SAD2SIRGAS` | Versão interativa: pergunta dE, dN, rotação e base |

**O que o `.bat` faz:**
1. Lê `DX` e `DY` da configuração (se estiverem zerados, ele **para** e avisa — evita rodar sem querer)
2. Acha o `accoreconsole.exe` da versão mais nova instalada (ou usa o caminho em `ACC`)
3. Acha o LISP ao lado do `.bat` ou em `..\lisp\`
4. Pede a pasta dos DWGs (aceita arrastar a pasta em cima do `.bat`; Enter = subpasta `dwg`)
5. Gera um `.scr` temporário que carrega o LISP, chama `(sad2sirgas DX DY)` e faz `QSAVE`
6. Roda o accoreconsole em cada DWG e grava tudo em `LOG_SAD69_SIRGAS_<data>.txt` na pasta

**Configuração** (topo do `.bat`):
```bat
set "DX=0.0"   & rem dE em metros (SIRGAS - SAD69)
set "DY=0.0"   & rem dN em metros
set "ACC="     & rem vazio = detecta o accoreconsole
```

---

## 🔹 ANEXARTEMPLATE — XREF do template + sistema de coordenadas

**Arquivos:** [`lisp/xref_template_attach.lsp`](lisp/xref_template_attach.lsp) · [`batch/batch_xref_template_attach.bat`](batch/batch_xref_template_attach.bat) · [`scripts/xref_template_attach.scr`](scripts/xref_template_attach.scr)

Coloca um DWG "template" (por exemplo, ortofotos + base do projeto) como referência externa em todos os desenhos, já posicionado e atrás das linhas.

**O que cada parte do LISP faz:**

| Parte | Função |
|---|---|
| `(anexar-template tpl xname cs)` | Função principal. `tpl` = caminho do template, `xname` = nome da XREF (nome do arquivo sem `.dwg`), `cs` = código do sistema de coordenadas ou `nil` |
| Checagem inicial | Se já existe um bloco com o nome `xname`, **não anexa de novo** (pode rodar várias vezes sem duplicar) |
| Anexar | `INSUNITS = 6` (metros), cria a layer `XREF_TEMPLATE`, faz `-XREF` em modo **Overlay** em `0,0,0`, escala 1, rotação 0 |
| `DRAWORDER` | Manda a XREF para trás, para a ortofoto não cobrir o desenho |
| Sistema de coordenadas | Usa `ade_projsetwscode` (função do Map 3D/Civil 3D) para definir o sistema. Se a função não existir, só avisa |
| `c:ANEXARTEMPLATE` | Versão interativa: escolhe o template numa janela e digita o código do sistema |

**O que o `.bat` faz:**
1. Pede o caminho do template (ou usa `TPL` da configuração) e tira dele o nome da XREF automaticamente
2. Monta o `.scr` com `(anexar-template "template" "nome" "sistema")` — ou `nil` se `CS` estiver vazio
3. Roda o accoreconsole com `/product C3D` (necessário para a função de sistema de coordenadas)
4. **Pula o próprio template** se ele estiver na mesma pasta (evita referência circular)
5. Grava `LOG_XREF_TEMPLATE_<data>.txt` na pasta

**Configuração** (topo do `.bat`):
```bat
set "TPL="   & rem caminho do DWG template (vazio = pergunta na hora)
set "CS="    & rem código do sistema, ex.: SA-SIR-23S (vazio = não altera)
set "ACC="   & rem vazio = detecta o accoreconsole
```

---

## 🔹 VISRETAIN = 0 em lote

**Arquivo:** [`batch/batch_visretain_reset.bat`](batch/batch_visretain_reset.bat)

Com `VISRETAIN = 1`, o desenho "lembra" as mudanças feitas nas layers das XREFs (cor, ligar/desligar, congelar). Com `VISRETAIN = 0`, as layers das XREFs passam a seguir sempre o arquivo original quando ele é recarregado. Este `.bat` aplica isso em uma pasta inteira.

**Como funciona:**

| Parte | Função |
|---|---|
| Configuração | `ACCORE` (caminho do accoreconsole, vazio = detecta) e `IDIOMA` (`en-US`/`pt-BR`, só se der erro de idioma) |
| Script gerado | Um `.scr` de uma linha só em AutoLISP que: lê `VISRETAIN`; se já é 0 → `JA`; se o arquivo é somente leitura (`WRITESTAT`) → `SOMENTE_LEITURA`; senão muda para 0, faz `QSAVE` e confere `DBMOD` → `OK` ou `ERRO_SALVAR` |
| Arquivo-flag | O LISP grava o resultado num `.txt` temporário, que o `.bat` lê para saber o que aconteceu. Se o flag não existe, o DWG nem abriu → `ERRO_ABRIR` |
| `:proc` | Sub-rotina chamada para cada DWG: roda o accoreconsole, lê o flag e soma nos contadores |
| Log | `LOG_VISRETAIN_<data>.txt` com resumo (quantos OK, já estavam, somente leitura, erros) e a lista de arquivos; abre no Bloco de Notas no final |

**Como usar:** feche os DWGs, dê dois cliques no `.bat` e cole o caminho da pasta (ou arraste a pasta em cima dele, ou coloque o `.bat` dentro da pasta e aperte Enter).

---

## 🔹 PDFLAYOUT1 — PDF do Layout1 em lote

**Arquivo:** [`lisp/batch_publish_pdf_layout.lsp`](lisp/batch_publish_pdf_layout.lsp)

Gera **um PDF por DWG** do layout escolhido, usando o Page Setup salvo no layout, sem abrir os desenhos. Os PDFs vão para a subpasta `PDF` com o mesmo nome do DWG.

**O que cada parte faz:**

| Parte | Função |
|---|---|
| Configuração | `*pdf:layout*` (layout a imprimir, padrão `Layout1`), `*pdf:subpasta*` (pasta de saída, padrão `PDF`), `*pdf:ignorar*` (curingas de arquivos que não devem ser impressos, ex.: templates/XREFs) |
| `pdf:escolher-pasta` | Abre a janela do Windows para escolher a pasta (`Shell.Application`). Se falhar, pede o caminho digitado |
| `pdf:checar` | Abre cada DWG via **ObjectDBX** (sem abrir na tela) só para conferir se ele abre e se tem o layout. Retorna `OK`, `SEM` (não tem o layout) ou `ERRO` |
| Limpeza | Apaga o PDF antigo antes; se não conseguir (PDF aberto no leitor), marca erro |
| `pdf:gravar-dsd` | Escreve o arquivo `.dsd` (a "lista de pranchas" do Publish) com `Type=5` = um PDF por prancha |
| Publish | Roda `-PUBLISH` com `BACKGROUNDPLOT = 0` e `FILEDIA = 0`, esperando terminar |
| Conferência | Verifica se cada PDF foi criado. Se o Publish gerou `NOME-Layout1.pdf`, renomeia para `NOME.pdf` |
| Log | `PDF\LOG_PDF_<data>.txt` com resumo e listas (gerados, sem layout, erros, ignorados); abre no Bloco de Notas |
| `*error*` | Se der erro no meio, restaura `BACKGROUNDPLOT` e `FILEDIA` e fecha o log |

**Uso:** `APPLOAD` → `PDFLAYOUT1` → escolher a pasta.

---

## 🔹 TROCALW — Lineweight de uma layer em lote

**Arquivo:** [`lisp/batch_layer_lineweight.lsp`](lisp/batch_layer_lineweight.lsp)

Troca o **lineweight** de uma layer em todos os DWGs de uma pasta, sem abrir os desenhos na tela.

**O que cada parte faz:**

| Parte | Função |
|---|---|
| Configuração | `*lw:layer*` = nome da layer; `*lw:lw*` = novo valor em centésimos de mm (`50` = 0,50 mm, `80` = 0,80 mm, `100` = 1,00 mm) |
| `lw:lw->txt` | Converte o código do lineweight em texto (`ByLayer`, `ByBlock`, `Default` ou `0.50 mm`) para o log |
| `lw:escolher-pasta` | Janela do Windows para escolher a pasta |
| `lw:processar` | Para cada arquivo: se ele **já está aberto** no Civil 3D, usa o documento aberto; senão abre via **ObjectDBX**. Procura a layer, compara o valor, altera e salva |
| Status | `OK` (alterado e salvo) · `JA` (já estava no valor) · `SEM` (não tem a layer) · `ABERTO` (alterado mas **não salvo**, porque o arquivo estava aberto e poderia salvar outras alterações suas) · `ERRO` |
| Log | `LOG_LINEWEIGHT_<data>.txt` na pasta, com resumo e lista por status; abre no Bloco de Notas |

**Uso:** edite a configuração no topo do arquivo → `APPLOAD` → `TROCALW` → escolher a pasta.

---

## 🧰 Como rodar os `.bat`

Os `.bat` usam o **accoreconsole** (o AutoCAD/Civil 3D "sem tela"), que já vem instalado com o Civil 3D em `C:\Program Files\Autodesk\AutoCAD 20xx\`.

1. Deixe o `.bat` na pasta `batch/` (ele acha o LISP em `..\lisp\`) **ou** copie o `.bat` e o `.lsp` para a mesma pasta
2. Edite a seção `CONFIGURACAO` no topo do `.bat` (Bloco de Notas)
3. Dê dois cliques, ou arraste a pasta com os DWGs em cima do `.bat`
4. Confira o log gerado na pasta dos DWGs

---

## ⚙️ Como carregar os LISPs

1. No Civil 3D, digite `APPLOAD`
2. Selecione o `.lsp` e clique em **Load**
3. Digite o comando (`HIDRO`, `HIDROEST`, `SAD2SIRGAS`, `ANEXARTEMPLATE`, `PDFLAYOUT1` ou `TROCALW`)

Para carregar sempre ao abrir o Civil 3D, adicione o arquivo em **Startup Suite** (dentro do `APPLOAD`).

## 📋 Requisitos

- Autodesk Civil 3D 2024 (Windows)
- ActiveX/COM habilitado (padrão)
- Dynamo for Civil 3D (para o script Python)
- `accoreconsole.exe` (vem com o Civil 3D) para os `.bat`
- Map 3D / Civil 3D (`/product C3D`) para definir o sistema de coordenadas no `ANEXARTEMPLATE`
