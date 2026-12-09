# Oi, eu sou o RyuGolpao 👋

**Projetista Técnico** com experiência em **automação CAD** e dev solo de jogos no **Roblox** (Luau) — combate, VFX e sistemas que deixam o jogo com cara de anime.

📺 YouTube: [@GolpaoDev](https://www.youtube.com/@GolpaoDev)

## 🎮 Jogos no Roblox

### ⚔️ [Glad — Battlegrounds](https://www.roblox.com/pt/games/117292426759599/GLAD)
Battlegrounds dinâmico e **free to play**, sem pagar pra ter vantagem.
- Combate com M1, block, dash, habilidades e Awakenings cosméticos
- Mapa destrutível
- **Modo Caos**: minigame para até 12 jogadores com desastres e regras sorteadas — quem morre vira fantasma e continua jogando
- Em desenvolvimento: **Modo História** cooperativo (até 4 jogadores)
- ▶️ [Jogar no Roblox](https://www.roblox.com/pt/games/117292426759599/GLAD) · 📂 [Repositório](https://github.com/RyuGolpao/glad) · 💬 [Discord](https://discord.gg/2P4SyYkG4K)

### 😂 [Roube um Meme Brazuka](https://www.roblox.com/pt/games/139325319960872/Roube-um-Meme-Brazuka)
Jogo de diversão e entretenimento — pra se distrair e dar umas risadas.
- ▶️ [Jogar no Roblox](https://www.roblox.com/pt/games/139325319960872/Roube-um-Meme-Brazuka) · 📂 [Repositório](https://github.com/RyuGolpao/roube-um-meme-brazuka)

## 📐 Automação CAD
Rotinas em **AutoLISP** e scripts em **Dynamo** que eu crio para agilizar projetos rodoviários no **Civil 3D 2024**. 📂 [Ver todas](civil3d/)

| Rotina | Comando | O que faz |
|---|---|---|
| [HIDRO_TEXT.lsp](civil3d/lisp/HIDRO_TEXT.lsp) | `HIDRO` | Escreve a 3D Surface Area da superfície em um MText (`Área Hidro = XXXX,XX m²`) |
| [HIDROEST_CRIAR_v4_5.lsp](civil3d/lisp/HIDROEST_CRIAR_v4_5.lsp) | `HIDROEST` | Cria uma superfície TIN a partir de polilinhas 3D, nomeada pelas estacas do alinhamento |
| [nota_servico_cogo_points.py](civil3d/dynamo/nota_servico_cogo_points.py) | Dynamo | Lê o CSV da nota de serviço e cria COGO Points por estaca + offset |
| [surface_area3d_export.lsp](civil3d/lisp/surface_area3d_export.lsp) | `HIDRO3D` | Exporta a Área 3D de todas as superfícies para uma planilha CSV com totais e log |
| [solid_to_hatch.lsp](civil3d/lisp/solid_to_hatch.lsp) | `SOL2HACH` | Converte os SOLIDs da análise de elevação em poucas hachuras por layer + cor |
| [dwg_cleanup_optimize.lsp](civil3d/lisp/dwg_cleanup_optimize.lsp) | `DIAGPESO` · `LIMPADWG` · `HACHLEVE` | Diagnostica o peso do DWG, limpa e simplifica hachuras |
| [datum_sad69_to_sirgas2000.lsp](civil3d/lisp/datum_sad69_to_sirgas2000.lsp) + [.bat](civil3d/batch/batch_sad69_to_sirgas2000.bat) | `SAD2SIRGAS` | Converte DWGs de SAD69 para SIRGAS 2000 (deslocamento do ProGriD), em lote |
| [xref_template_attach.lsp](civil3d/lisp/xref_template_attach.lsp) + [.bat](civil3d/batch/batch_xref_template_attach.bat) | `ANEXARTEMPLATE` | Anexa um template (ortofoto/base) como XREF e define o sistema de coordenadas, em lote |
| [xref_clip_replace.lsp](civil3d/lisp/xref_clip_replace.lsp) + [.bat](civil3d/batch/batch_xref_clip_replace.bat) | `TROCAXREF` | Troca XREFs antigos recortados pelo XREF do template mantendo o mesmo XCLIP, em lote |
| [batch_visretain_reset.bat](civil3d/batch/batch_visretain_reset.bat) | Batch | Define `VISRETAIN = 0` em todos os DWGs de uma pasta, com log |
| [batch_publish_pdf_layout.lsp](civil3d/lisp/batch_publish_pdf_layout.lsp) | `PDFLAYOUT1` | Gera um PDF do Layout1 de cada DWG da pasta, sem abrir os desenhos |
| [batch_layer_lineweight.lsp](civil3d/lisp/batch_layer_lineweight.lsp) | `TROCALW` | Troca o lineweight de uma layer em todos os DWGs da pasta (ObjectDBX) |

## 🛠️ Ferramentas
**Jogos:** Roblox Studio · Luau · Knit · ProfileService · Moon Animator · Eclipse Animator<br>
**CAD:** AutoLISP · Visual LISP (ActiveX/ObjectDBX) · Batch + accoreconsole · Dynamo

## 📓 Devlog
As atualizações de cada jogo ficam nos repositórios dos projetos.
