;;; HIDROEST_CRIAR_v4_5.LSP
;;; Civil 3D 2024 - cria uma superficie TIN a partir de polilinhas 3D selecionadas.
;;; Nome: SUPERFICIE-HIDRO_EST-<estaca completa / 20>-<estaca completa / 20>
;;; Estilo: TRI_PTO_BRD | Layer: _Superficies | Breaklines: Standard | DrawOrder: Front
;;; Requer AutoCAD/Civil 3D com ActiveX habilitado (Windows).

(vl-load-com)

;;; Altere este nome conforme o alinhamento utilizado no desenho.
(setq *HIDROEST-ALIGNMENT-NAME* "ALINHAMENTO PL")

(defun hidro:release (obj)
  (if (and obj (= (type obj) 'VLA-OBJECT))
    (vl-catch-all-apply 'vlax-release-object (list obj)))
)

(defun hidro:ensure-layer (doc lay / lays found)
  (setq lays (vla-get-Layers doc)
        found (vl-catch-all-apply 'vla-Item (list lays lay)))
  (if (vl-catch-all-error-p found)
    (setq found (vla-Add lays lay)))
  found
)

(defun hidro:station-string (aln sta / r)
  (setq r (vl-catch-all-apply 'vlax-invoke-method
           (list aln 'GetStationStringWithEquations sta)))
  (if (vl-catch-all-error-p r) nil r)
)

(defun hidro:station-label (aln sta / idx)
  ;; Usa diretamente a estaca numerica retornada por StationOffset.
  ;; No Civil 3D, para este fluxo, 213+000 = 213000 unidades;
  ;; dividir por 20 gera o indice de 20 m: 213000 / 20 = 10650.
  ;; Nao consulta GetStationStringWithEquations, pois a conversao textual
  ;; estava retornando 0+000 em alguns desenhos e gerando nomes 0-0.
  (if (and (numberp sta) (>= sta 0.0))
    (progn
      (setq idx (fix (/ sta 20.0)))
      (itoa idx)
    )
    nil
  )
)

(defun hidro:vertex-stations (pl aln / endp i p sta off res vals)
  (setq endp (vlax-curve-getEndParam pl)
        i 0 vals nil)
  (while (<= i endp)
    (setq p (vlax-curve-getPointAtParam pl i))
    (if p
      (progn
        (setq sta nil off nil)
        (setq res
          (vl-catch-all-apply 'vlax-invoke-method
            (list aln 'StationOffset (car p) (cadr p) 'sta 'off)))
        (if (and (not (vl-catch-all-error-p res)) (numberp sta))
          (setq vals (cons sta vals)))
      )
    )
    (setq i (1+ i))
  )
  vals
)

(defun hidro:ss->object-variant (ss / i sa)
  ;; Converte o selection set em SAFEARRAY de objetos COM,
  ;; formato utilizado pelo método AddStandardBreakline.
  (setq i 0
        sa (vlax-make-safearray vlax-vbObject (cons 0 (1- (sslength ss)))))
  (repeat (sslength ss)
    (vlax-safearray-put-element sa i
      (vlax-ename->vla-object (ssname ss i)))
    (setq i (1+ i)))
  (vlax-make-variant sa)
)

(defun hidro:get-c3d-version ()
  ;; Civil 3D 2024 usa ProgID 13.6.
  "13.6"
)

(defun hidro:find-in-collection (coll wanted / found a nm)
  ;; Procura um alinhamento dentro de uma colecao COM.
  (setq found nil)
  (if coll
    (vlax-for a coll
      (setq nm (vl-catch-all-apply 'vla-get-Name (list a)))
      (if (and (not (vl-catch-all-error-p nm))
               (= (strcase nm) (strcase wanted)))
        (setq found a)
      )
    )
  )
  found
)

(defun hidro:find-alignment (c3ddoc wanted / coll found sites site siteAlignments)
  ;; Alinhamentos sem site ficam em AlignmentsSiteless.
  ;; Alinhamentos associados a um site ficam em Site.Alignments.
  ;; AeccDocument nao possui uma propriedade simples chamada Alignments.
  (setq found nil)
  (setq coll
    (vl-catch-all-apply 'vlax-get-property (list c3ddoc 'AlignmentsSiteless))
  )
  (if (not (vl-catch-all-error-p coll))
    (setq found (hidro:find-in-collection coll wanted))
  )
  (if (null found)
    (progn
      (setq sites
        (vl-catch-all-apply 'vlax-get-property (list c3ddoc 'Sites))
      )
      (if (not (vl-catch-all-error-p sites))
        (vlax-for site sites
          (setq siteAlignments
            (vl-catch-all-apply 'vlax-get-property (list site 'Alignments))
          )
          (if (and (null found) (not (vl-catch-all-error-p siteAlignments)))
            (setq found (hidro:find-in-collection siteAlignments wanted))
          )
        )
      )
    )
  )
  found
)

(defun hidro:alignment-score (ss aln / i ent obj vals total count score flags v)
  ;; Media do offset absoluto de todos os vertices selecionados.
  ;; Menor media = alinhamento mais proximo do conjunto de polilinhas.
  (setq i 0 total 0.0 count 0)
  (while (< i (sslength ss))
    (setq ent (ssname ss i)
          flags (cdr (assoc 70 (entget ent))))
    (if (= 8 (logand 8 (if flags flags 0)))
      (progn
        (setq obj (vlax-ename->vla-object ent)
              vals (hidro:vertex-offsets obj aln))
        (foreach v vals
          (setq total (+ total (abs v))
                count (1+ count)))))
    (setq i (1+ i)))
  (if (> count 0) (/ total count) nil)
)

(defun hidro:vertex-offsets (pl aln / endp i p sta off res vals)
  (setq endp (vlax-curve-getEndParam pl) i 0 vals nil)
  (while (<= i endp)
    (setq p (vlax-curve-getPointAtParam pl i))
    (if p
      (progn
        (setq sta nil off nil)
        (setq res
          (vl-catch-all-apply 'vlax-invoke-method
            (list aln 'StationOffset (car p) (cadr p) 'sta 'off)))
        (if (and (not (vl-catch-all-error-p res)) (numberp off))
          (setq vals (cons off vals)))))
    (setq i (1+ i)))
  vals
)

(defun hidro:choose-alignment (c3ddoc ss / pl t3 scorePL scoreT3 chosen)
  (setq pl (hidro:find-alignment c3ddoc "ALINHAMENTO PL")
        t3 (hidro:find-alignment c3ddoc "ALINHAMENTO_T3"))
  (cond
    ((and pl t3)
      (setq scorePL (hidro:alignment-score ss pl)
            scoreT3 (hidro:alignment-score ss t3))
      (cond
        ((and scorePL scoreT3)
          (if (<= scorePL scoreT3)
            (progn (setq chosen pl) (princ (strcat "\nAlinhamento automatico: ALINHAMENTO PL (offset medio " (rtos scorePL 2 3) " m).")))
            (progn (setq chosen t3) (princ (strcat "\nAlinhamento automatico: ALINHAMENTO_T3 (offset medio " (rtos scoreT3 2 3) " m).")))))
        (scorePL (setq chosen pl) (princ "\nALINHAMENTO_T3 sem projecoes validas; usando ALINHAMENTO PL."))
        (scoreT3 (setq chosen t3) (princ "\nALINHAMENTO PL sem projecoes validas; usando ALINHAMENTO_T3."))
        (T (princ "\nNao foi possivel projetar os vertices em nenhum alinhamento."))))
    (pl (setq chosen pl) (princ "\nALINHAMENTO_T3 nao encontrado; usando ALINHAMENTO PL."))
    (t3 (setq chosen t3) (princ "\nALINHAMENTO PL nao encontrado; usando ALINHAMENTO_T3."))
    (T (princ "\nNao encontrei ALINHAMENTO PL nem ALINHAMENTO_T3 no desenho.")))
  chosen
)

(defun c:HIDROEST (/ *error* acad doc ver app c3ddoc surfaces data surf
                     layerObj ss ss3d aln i ent flags obj allsta vals
                     staMin staMax labelMin labelMax surfName breaks arr result)
  (vl-load-com)
  (setq acad (vlax-get-acad-object)
        doc (vla-get-ActiveDocument acad))

  (defun *error* (msg)
    (if (and msg (/= msg "Function cancelled") (/= msg "quit / exit abort"))
      (princ (strcat "\nHIDROEST - Erro: " msg)))
    (if surf (hidro:release surf))
    (if data (hidro:release data))
    (if surfaces (hidro:release surfaces))
    (if c3ddoc (hidro:release c3ddoc))
    (if app (hidro:release app))
    (if layerObj (hidro:release layerObj))
      (if aln (hidro:release aln))
    (princ)
  )

  (princ "\n=== HIDROEST - Criar superficie hidrografica ===")
  (princ "\nSelecione as POLILINHAS 3D que formarão a superficie.")
  (setq ss (ssget '((0 . "POLYLINE"))))
  (if (null ss)
    (progn (princ "\nNenhuma polilinha selecionada.") (princ))
    (progn
      ;; Conecta ao Civil 3D 2024 e localiza somente o alinhamento definido na variavel.
      (setq ver (hidro:get-c3d-version)
            app (vla-GetInterfaceObject acad (strcat "AeccXUiLand.AeccApplication." ver)))
      (setq c3ddoc (vla-get-ActiveDocument app))
      (setq aln (hidro:find-alignment c3ddoc *HIDROEST-ALIGNMENT-NAME*))
      (if (null aln)
        (princ (strcat "\nNao encontrei o alinhamento: " *HIDROEST-ALIGNMENT-NAME* ". Confira o nome na variavel no inicio do LISP."))
        (progn
              ;; Filtra apenas polilinhas 3D e calcula suas estacas.
              (setq allsta nil i 0 ss3d (ssadd))
              (while (< i (sslength ss))
                (setq ent (ssname ss i)
                      flags (cdr (assoc 70 (entget ent))))
                (if (= 8 (logand 8 (if flags flags 0)))
                  (progn
                    (ssadd ent ss3d)
                    (setq obj (vlax-ename->vla-object ent)
                          vals (hidro:vertex-stations obj aln)
                          allsta (append vals allsta)))
                )
                (setq i (1+ i)))

              (if (or (null allsta) (= 0 (sslength ss3d)))
                (princ "\nNao encontrei polilinhas 3D com vertices validos em relacao ao alinhamento.")
                (progn
                  (setq staMin (apply 'min allsta)
                        staMax (apply 'max allsta)
                        labelMin (hidro:station-label aln staMin)
                        labelMax (hidro:station-label aln staMax)
                        surfName (strcat "SUPERFICIE-HIDRO_EST-" labelMin "-" labelMax))

                  ;; A conexao com o Civil 3D ja foi aberta para localizar o alinhamento.
                  (setq surfaces (vlax-get c3ddoc 'Surfaces)
                        data (vla-GetInterfaceObject acad (strcat "AeccXLand.AeccTinCreationData." ver)))

                  ;; Confere o estilo solicitado antes de criar a superficie.
                  (vlax-put data 'Name surfName)
                  (vlax-put data 'Description "Superficie hidro criada pelo comando HIDROEST")
                  (vlax-put data 'Layer "_Superficies")
                  (vlax-put data 'BaseLayer "_Superficies")
                  (vlax-put data 'Style "TRI_PTO_BRD")

                  ;; Garante que a layer exista no desenho AutoCAD.
                  (setq layerObj (hidro:ensure-layer doc "_Superficies"))

                  (princ (strcat "\nEstaca inicial: " labelMin))
                  (princ (strcat "\nEstaca final:   " labelMax))
                  (princ (strcat "\nCriando: " surfName))

                  (setq surf (vlax-invoke-method surfaces 'AddTinSurface data))
                  (setq breaks (vlax-get surf 'Breaklines)
                        arr (hidro:ss->object-variant ss3d))

                  ;; Standard Breakline. Mid-ordinate = 0.1.
                  (setq result
                    (vl-catch-all-apply 'vlax-invoke-method
                      (list breaks 'AddStandardBreakline arr
                        "Breaklines adicionadas pelo HIDROEST" 0.1)))

                  (if (vl-catch-all-error-p result)
                    (progn
                      (princ (strcat "\nFalha ao adicionar Standard Breaklines: "
                        (vl-catch-all-error-message result)))
                      (princ "\nA superficie foi criada, mas pode estar vazia. Verifique-a antes de continuar."))
                    (progn
                      (vlax-invoke-method surf 'Rebuild)
                      (princ "\nSuperficie criada e reconstruida com sucesso!")
                      ;; Tenta colocar as polilinhas selecionadas na frente.
                      ;; DRAWORDER > Front altera somente a ordem de exibicao.
                      (if (> (sslength ss3d) 0)
                        (vl-catch-all-apply 'vl-cmdf
                          (list "_.DRAWORDER" ss3d "" "_Front"))
                      )
                      (princ "\nPolilinhas enviadas para Bring to Front (se suportado pelo desenho)."))
                  )
                  (princ (strcat "\nNome: " surfName))
                  (princ "\nLayer: _Superficies | Estilo: TRI_PTO_BRD | Tipo: Standard Breakline")
                )
              )
            )
        )
      )
    )
  )
  (hidro:release surf)
  (hidro:release data)
  (hidro:release surfaces)
  (hidro:release c3ddoc)
  (hidro:release app)
  (hidro:release layerObj)
  (hidro:release alnColl)
  (hidro:release aln)
  (princ)

(princ "\nHIDROEST carregado. Digite HIDROEST para criar a superficie.")
(princ)
