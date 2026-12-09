;;; ==========================================================================
;;;  surface_area3d_export.lsp  -  Civil 3D
;;;  Le a "Surface area 3D" (Properties > Statistics > Extended) de todas as
;;;  superficies do DWG, gera planilha CSV (Excel) e log de
;;;  ERROS / PENDENTES / CONCLUIDOS.
;;;
;;;  Comandos:
;;;    HIDRO3D       -> exporta a planilha + log
;;;    HIDRO3D-DIAG  -> mostra as propriedades COM de uma superficie (diagnostico)
;;;
;;;  Saida (na mesma pasta do DWG):
;;;    <NomeDoDWG>_Area3D.csv   (separador ";" e virgula decimal - Excel PT-BR)
;;;    <NomeDoDWG>_Area3D_LOG.txt
;;; ==========================================================================
(vl-load-com)

;;; Casas decimais da area na planilha
(setq *h3d:dec* 2)

;;; --------------------------------------------------------------------------
;;; Utilitarios
;;; --------------------------------------------------------------------------

;; Converte variant / safearray em valor LISP
(defun h3d:var->lisp (v / r)
  (cond
    ((= (type v) 'VARIANT) (h3d:var->lisp (vlax-variant-value v)))
    ((= (type v) 'SAFEARRAY)
     (setq r (vl-catch-all-apply 'vlax-safearray->list (list v)))
     (if (vl-catch-all-error-p r) nil r)
    )
    (T v)
  )
)

;; Le uma propriedade COM com seguranca (nil se nao existir / falhar)
(defun h3d:prop (obj prop / r)
  (if (and obj
           (= (type obj) 'VLA-OBJECT)
           (not (vl-catch-all-error-p
                  (setq r (vl-catch-all-apply 'vlax-property-available-p (list obj prop)))
                ))
           r
           (not (vl-catch-all-error-p
                  (setq r (vl-catch-all-apply 'vlax-get-property (list obj prop)))
                ))
      )
    (h3d:var->lisp r)
  )
)

;; Achata lista aninhada (pontos dentro de arrays etc.)
(defun h3d:flat (l / out)
  (foreach e l
    (setq e (h3d:var->lisp e))
    (if (listp e)
      (foreach x (h3d:flat e) (setq out (cons x out)))
      (setq out (cons e out))
    )
  )
  (reverse out)
)

;; Substitui todas as ocorrencias de OLD por NEW em S
(defun h3d:subst-all (new old s / p)
  (setq p 0)
  (while (setq p (vl-string-search old s p))
    (setq s (strcat (substr s 1 p) new (substr s (+ p 1 (strlen old))))
          p (+ p (strlen new))
    )
  )
  s
)

;; Texto seguro para CSV
(defun h3d:csv (s)
  (if (or (vl-string-search ";" s) (vl-string-search "\"" s))
    (strcat "\"" (h3d:subst-all "\"\"" "\"" s) "\"")
    s
  )
)

;; Numero com virgula decimal
(defun h3d:num (n)
  (vl-string-translate "." "," (rtos n 2 *h3d:dec*))
)

;; Handle da entidade
(defun h3d:handle (ent / h)
  (if (setq h (cdr (assoc 5 (entget ent)))) h "?")
)

;;; --------------------------------------------------------------------------
;;; Leitura da area 3D
;;; --------------------------------------------------------------------------

;; 1) Via Statistics (o mesmo valor de Properties > Statistics > Extended)
(defun h3d:area-stats (obj / st v x)
  (if (setq st (h3d:prop obj "Statistics"))
    (foreach p '("Area3D" "SurfaceArea3D" "Area3d" "SurfaceArea3d"
                 "Surface3DArea" "Area3DSurface")
      (if (not v)
        (progn
          (setq x (h3d:prop st p))
          (if (numberp x) (setq v (float x)))
        )
      )
    )
  )
  v
)

;; 2) Alternativa: soma das areas dos triangulos visiveis da TIN
(defun h3d:area-tri (obj / lst a p1 p2 p3 u v cx cy cz)
  (setq lst (h3d:prop obj "OutputTriangles"))
  (if (and lst (listp lst))
    (progn
      (setq lst (h3d:flat lst))
      (if (and (nth 8 lst) (vl-every 'numberp lst))
        (progn
          (setq a 0.0)
          (while (nth 8 lst)
            (setq p1  (list (car lst) (cadr lst) (caddr lst))
                  lst (cdddr lst)
                  p2  (list (car lst) (cadr lst) (caddr lst))
                  lst (cdddr lst)
                  p3  (list (car lst) (cadr lst) (caddr lst))
                  lst (cdddr lst)
                  u   (mapcar '- p2 p1)
                  v   (mapcar '- p3 p1)
                  cx  (- (* (cadr u) (caddr v)) (* (caddr u) (cadr v)))
                  cy  (- (* (caddr u) (car v)) (* (car u) (caddr v)))
                  cz  (- (* (car u) (cadr v)) (* (cadr u) (car v)))
                  a   (+ a (* 0.5 (sqrt (+ (* cx cx) (* cy cy) (* cz cz)))))
            )
          )
          a
        )
      )
    )
  )
)

;; Superficie desatualizada (Out of date)?
(defun h3d:desatualizada-p (obj / r x)
  (foreach p '("IsOutOfDate" "OutOfDate")
    (if (null r)
      (progn
        (setq x (h3d:prop obj p))
        (if (member x (list :vlax-true T -1)) (setq r T))
      )
    )
  )
  r
)

;; Tenta reconstruir a superficie
(defun h3d:rebuild (obj / ok)
  (foreach m '("Rebuild" "Update")
    (if (and (not ok)
             (not (vl-catch-all-error-p
                    (vl-catch-all-apply 'vlax-invoke-method (list obj m))
                  ))
        )
      (setq ok T)
    )
  )
  ok
)

;; Processa uma superficie -> (nome area status observacao)
(defun h3d:processar (obj nome reb / area desat msg)
  (setq desat (h3d:desatualizada-p obj)
        msg   ""
  )
  (if (and desat (= reb "Sim"))
    (if (h3d:rebuild obj)
      (setq desat (h3d:desatualizada-p obj)
            msg   "Reconstruida. "
      )
      (setq msg "Falha ao reconstruir. ")
    )
  )
  (cond
    ((setq area (h3d:area-stats obj)))
    ((setq area (h3d:area-tri obj))
     (setq msg (strcat msg "Area calculada pelos triangulos (Statistics indisponivel). "))
    )
  )
  (cond
    ((null area)
     (list nome nil "ERRO" (strcat msg "Nao foi possivel ler a Area 3D."))
    )
    ((<= area 0.0)
     (list nome area "PENDENTE"
           (strcat msg "Area 3D = 0 (superficie vazia, sem dados ou sem triangulos).")
     )
    )
    (desat
     (list nome area "PENDENTE"
           (strcat msg "Superficie desatualizada (Out of date) - rode Rebuild e exporte de novo.")
     )
    )
    (T (list nome area "CONCLUIDO" msg))
  )
)

;;; --------------------------------------------------------------------------
;;; Comando principal
;;; --------------------------------------------------------------------------
(defun c:HIDRO3D (/ *error* modo filtro reb flt ss i ent obj nome r res idx
                    nOk nErr nPend tOk tPend base csv logp f lf ts linha
                    grupo abrir)

  (defun *error* (m)
    (if f (close f))
    (if lf (close lf))
    (if (not (wcmatch (strcase m) "*BREAK*,*CANCEL*,*EXIT*"))
      (princ (strcat "\nErro: " m))
    )
    (princ)
  )

  ;; ---- Opcoes ----
  (initget "Todas Selecionar")
  (setq modo (cond ((getkword "\nSuperficies [Todas/Selecionar] <Todas>: ")) ("Todas")))
  (setq filtro (getstring T "\nFiltro de nome com curinga (ex.: *HIDRO*) <*>: "))
  (if (= filtro "") (setq filtro "*"))
  (initget "Sim Nao")
  (setq reb (cond ((getkword "\nTentar reconstruir superficies desatualizadas? [Sim/Nao] <Nao>: "))
                  ("Nao")
            )
  )

  (setq flt '((-4 . "<OR")
              (0 . "AECC_TIN_SURFACE")
              (0 . "AECC_GRID_SURFACE")
              (-4 . "OR>")
             )
  )
  (setq ss (if (= modo "Todas") (ssget "_X" flt) (ssget flt)))

  (if (null ss)
    (princ "\nNenhuma superficie TIN/Grid encontrada.")
    (progn
      ;; ---- Processamento ----
      (princ (strcat "\nProcessando " (itoa (sslength ss)) " superficie(s)..."))
      (setq i 0)
      (repeat (sslength ss)
        (setq ent (ssname ss i)
              i   (1+ i)
              obj (vl-catch-all-apply 'vlax-ename->vla-object (list ent))
        )
        (if (vl-catch-all-error-p obj)
          (setq res (cons (list (strcat "<Handle " (h3d:handle ent) ">") nil "ERRO"
                                (strcat "Falha ao acessar objeto: "
                                        (vl-catch-all-error-message obj)))
                          res))
          (progn
            (setq nome (h3d:prop obj "Name"))
            (if (/= (type nome) 'STR)
              (setq nome (strcat "<Handle " (h3d:handle ent) ">"))
            )
            (if (wcmatch (strcase nome) (strcase filtro))
              (progn
                (setq r (vl-catch-all-apply 'h3d:processar (list obj nome reb)))
                (if (vl-catch-all-error-p r)
                  (setq r (list nome nil "ERRO"
                                (strcat "Excecao: " (vl-catch-all-error-message r))))
                )
                (setq res (cons r res))
              )
            )
          )
        )
      )

      (if (null res)
        (princ (strcat "\nNenhuma superficie corresponde ao filtro \"" filtro "\"."))
        (progn
          ;; ---- Ordena por nome ----
          (setq idx (vl-sort-i (mapcar '(lambda (x) (strcase (car x))) res) '<)
                res (mapcar '(lambda (n) (nth n res)) idx)
          )

          ;; ---- Totais ----
          (setq nOk 0 nErr 0 nPend 0 tOk 0.0 tPend 0.0)
          (foreach x res
            (cond
              ((= (caddr x) "CONCLUIDO") (setq nOk (1+ nOk) tOk (+ tOk (cadr x))))
              ((= (caddr x) "PENDENTE")
               (setq nPend (1+ nPend))
               (if (cadr x) (setq tPend (+ tPend (cadr x))))
              )
              (T (setq nErr (1+ nErr)))
            )
          )

          ;; ---- Arquivos ----
          (setq base (strcat (getvar "DWGPREFIX")
                             (vl-filename-base (getvar "DWGNAME"))
                             "_Area3D")
                csv  (strcat base ".csv")
                logp (strcat base "_LOG.txt")
          )
          (if (null (setq f (open csv "w")))
            ;; arquivo aberto no Excel? cria outro com data/hora
            (progn
              (setq ts   (menucmd "M=$(edtime,$(getvar,date),YYYYMODD-HHMMSS)")
                    csv  (strcat base "_" ts ".csv")
                    logp (strcat base "_" ts "_LOG.txt")
                    f    (open csv "w")
              )
            )
          )

          (if (null f)
            (princ (strcat "\nERRO: nao foi possivel criar o arquivo " csv))
            (progn
              ;; ---- Planilha CSV ----
              (write-line "Nome da Superficie;Area 3D (m2);Status;Observacao" f)
              (foreach x res
                (write-line
                  (strcat (h3d:csv (car x)) ";"
                          (if (cadr x) (h3d:num (cadr x)) "") ";"
                          (caddr x) ";"
                          (h3d:csv (cadddr x)))
                  f
                )
              )
              (write-line "" f)
              (write-line (strcat "TOTAL CONCLUIDAS (" (itoa nOk) ");" (h3d:num tOk) ";;") f)
              (write-line (strcat "TOTAL PENDENTES (" (itoa nPend) ");" (h3d:num tPend) ";;Revisar") f)
              (write-line (strcat "TOTAL GERAL;" (h3d:num (+ tOk tPend)) ";;") f)
              (write-line (strcat "ERROS (sem area);" (itoa nErr) ";;") f)
              (close f)
              (setq f nil)

              ;; ---- Log (arquivo + linha de comando) ----
              (setq lf (open logp "w"))
              (setq linha (strcat "LOG HIDRO3D - " (getvar "DWGNAME") " - "
                                  (menucmd "M=$(edtime,$(getvar,date),DD/MO/YYYY HH:MM:SS)")))
              (princ (strcat "\n\n" linha))
              (if lf (write-line linha lf))
              (foreach grupo '("ERRO" "PENDENTE" "CONCLUIDO")
                (setq linha (strcat "\n---- " grupo "S ----"))
                (princ linha)
                (if lf (write-line (substr linha 2) lf))
                (foreach x res
                  (if (= (caddr x) grupo)
                    (progn
                      (setq linha (strcat "[" grupo "] " (car x)
                                          (if (cadr x)
                                            (strcat " = " (h3d:num (cadr x)) " m2")
                                            "")
                                          (if (/= (cadddr x) "")
                                            (strcat "  -> " (cadddr x))
                                            "")))
                      (princ (strcat "\n" linha))
                      (if lf (write-line linha lf))
                    )
                  )
                )
              )
              (foreach linha
                (list
                  "=================================================="
                  (strcat "Concluidas : " (itoa nOk)   "   Area: " (h3d:num tOk) " m2")
                  (strcat "Pendentes  : " (itoa nPend) "   Area: " (h3d:num tPend) " m2")
                  (strcat "Erros      : " (itoa nErr))
                  (strcat "AREA 3D TOTAL: " (h3d:num (+ tOk tPend)) " m2")
                  (strcat "Planilha: " csv)
                  (strcat "Log     : " logp)
                  "=================================================="
                )
                (princ (strcat "\n" linha))
                (if lf (write-line linha lf))
              )
              (if lf (progn (close lf) (setq lf nil)))
              (textscr)

              ;; ---- Abrir planilha ----
              (initget "Sim Nao")
              (setq abrir (cond ((getkword "\nAbrir a planilha agora? [Sim/Nao] <Sim>: ")) ("Sim")))
              (if (= abrir "Sim")
                (vl-catch-all-apply 'startapp (list "explorer" (strcat "\"" csv "\"")))
              )
            )
          )
        )
      )
    )
  )
  (princ)
)

;;; --------------------------------------------------------------------------
;;; Diagnostico: lista as propriedades COM de uma superficie e das Statistics
;;; --------------------------------------------------------------------------
(defun c:HIDRO3D-DIAG (/ e o st)
  (if (setq e (car (entsel "\nSelecione uma superficie: ")))
    (progn
      (setq o (vlax-ename->vla-object e))
      (princ "\n=========== SUPERFICIE ===========")
      (vlax-dump-object o)
      (setq st (h3d:prop o "Statistics"))
      (if (= (type st) 'VLA-OBJECT)
        (progn
          (princ "\n=========== STATISTICS ===========")
          (vlax-dump-object st)
        )
        (princ "\nPropriedade Statistics indisponivel via COM.")
      )
      (princ (strcat "\nArea 3D (Statistics): "
                     (if (setq e (h3d:area-stats o)) (h3d:num e) "nao lida")))
      (textscr)
    )
  )
  (princ)
)

(princ "\nsurface_area3d_export carregado. Comandos: HIDRO3D  |  HIDRO3D-DIAG")
(princ)
