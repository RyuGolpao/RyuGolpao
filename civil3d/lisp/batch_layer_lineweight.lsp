;;; ==========================================================================
;;; batch_layer_lineweight.lsp
;;; Troca o Lineweight de uma layer (definida na CONFIGURACAO abaixo) em todos
;;; os DWGs de uma pasta (processamento em lote via ObjectDBX, sem abrir os
;;; desenhos na tela) e gera um log .txt na propria pasta.
;;;
;;; Como usar no Civil 3D:
;;;   1. APPLOAD  -> carregar este arquivo
;;;   2. Digitar o comando:  TROCALW
;;;   3. Escolher a pasta com os DWGs
;;;
;;; FACA UM BACKUP DA PASTA ANTES DE RODAR.
;;; ==========================================================================

(vl-load-com)

;;; ----------------------------- CONFIGURACAO ------------------------------
(setq *lw:layer* "LAYER_ALVO")   ; nome da layer procurada (troque pelo nome real)
(setq *lw:lw*    50)             ; 50 = 0.50 mm  (ex: 30 = 0.30 mm, 80 = 0.80 mm, 100 = 1.00 mm)
;;; -------------------------------------------------------------------------

(defun lw:lw->txt (lw)
  (cond ((= lw -1) "ByLayer")
        ((= lw -2) "ByBlock")
        ((= lw -3) "Default")
        (t (strcat (rtos (/ lw 100.0) 2 2) " mm"))
  )
)

(defun lw:linha () "------------------------------------------------------------")

;;; Janela para escolher a pasta
(defun lw:escolher-pasta ( / sh fld self path)
  (setq sh (vl-catch-all-apply 'vla-getinterfaceobject
             (list (vlax-get-acad-object) "Shell.Application")))
  (if (not (vl-catch-all-error-p sh))
    (progn
      (setq fld (vl-catch-all-apply 'vlax-invoke-method
                  (list sh 'BrowseForFolder 0 "Selecione a pasta com os arquivos DWG" 0)))
      (if (and fld (not (vl-catch-all-error-p fld)))
        (progn
          (setq self (vlax-get-property fld 'Self)
                path (vlax-get-property self 'Path))
          (vlax-release-object self)
          (vlax-release-object fld)
        )
      )
      (vlax-release-object sh)
    )
  )
  (if (and path (vl-file-directory-p path)) path)
)

;;; Processa um arquivo. Retorna (STATUS . "mensagem")
;;; STATUS: "OK" "JA" "SEM" "ABERTO" "ERRO"
(defun lw:processar (caminho abertos / doc aberto dbx r e lay lwAnt res)
  (if (setq aberto (cdr (assoc (strcase caminho) abertos)))
    ;; arquivo ja esta aberto nesta sessao do Civil 3D -> usa o documento aberto
    (setq doc aberto)
    ;; arquivo fechado -> abre via ObjectDBX
    (progn
      (setq dbx (vl-catch-all-apply 'vla-getinterfaceobject
                  (list (vlax-get-acad-object)
                        (strcat "ObjectDBX.AxDbDocument."
                                (substr (getvar "ACADVER") 1 2)))))
      (if (vl-catch-all-error-p dbx)
        (setq e   (strcat "Nao foi possivel iniciar o ObjectDBX: "
                          (vl-catch-all-error-message dbx))
              dbx nil)
        (progn
          (setq r (vl-catch-all-apply 'vla-open (list dbx caminho)))
          (if (vl-catch-all-error-p r)
            (setq e (strcat "Nao foi possivel abrir o arquivo (aberto por outro usuario, "
                            "corrompido ou de versao mais nova?): "
                            (vl-catch-all-error-message r)))
            (setq doc dbx)
          )
        )
      )
    )
  )

  (setq res
    (cond
      (e (cons "ERRO" e))

      ((vl-catch-all-error-p
         (setq lay (vl-catch-all-apply 'vla-item
                     (list (vla-get-layers doc) *lw:layer*))))
       (cons "SEM" (strcat "Layer " *lw:layer* " nao existe no arquivo")))

      ((= (setq lwAnt (vla-get-lineweight lay)) *lw:lw*)
       (cons "JA" (strcat "Ja estava com " (lw:lw->txt *lw:lw*) " (nada alterado)")))

      ((vl-catch-all-error-p
         (setq e (vl-catch-all-apply 'vla-put-lineweight (list lay *lw:lw*))))
       (cons "ERRO" (strcat "Layer encontrada, mas falhou ao alterar o lineweight: "
                            (vl-catch-all-error-message e))))

      ;; arquivo aberto na sessao: altera mas NAO salva (para nao salvar
      ;; outras alteracoes que o usuario tenha feito no desenho)
      (aberto
       (cons "ABERTO" (strcat "Lineweight " (lw:lw->txt lwAnt)
                              " -> " (lw:lw->txt *lw:lw*) " | arquivo estava ABERTO: salve manualmente")))

      ((vl-catch-all-error-p
         (setq e (vl-catch-all-apply 'vla-saveas (list doc caminho))))
       (cons "ERRO" (strcat "Layer alterada, mas falhou ao SALVAR (somente leitura / sem permissao?): "
                            (vl-catch-all-error-message e))))

      (t (cons "OK" (strcat "Lineweight " (lw:lw->txt lwAnt) " -> " (lw:lw->txt *lw:lw*))))
    )
  )
  (if (and dbx (not (vlax-object-released-p dbx))) (vlax-release-object dbx))
  res
)

;;; Monta uma secao do log para um status
(defun lw:secao (titulo status res / l)
  (setq l (vl-remove-if-not '(lambda (x) (= (car x) status)) res))
  (if l
    (append
      (list "" (strcat titulo " (" (itoa (length l)) ")") (lw:linha))
      (mapcar '(lambda (x) (strcat "  " (cadr x) "  ->  " (caddr x))) l)
    )
  )
)

;;; ------------------------------- COMANDO ---------------------------------
(defun c:TROCALW ( / *error* docs abertos pasta arqs res r caminho
                     nTotal nOk nJa nSem nAb nErr linhas stamp logpath f)

  (defun *error* (msg)
    (if f (close f))
    (if (not (wcmatch (strcase msg) "*BREAK*,*CANCEL*,*EXIT*"))
      (princ (strcat "\nErro: " msg))
    )
    (princ)
  )

  (setq docs (vla-get-documents (vlax-get-acad-object)))

  (setq pasta (lw:escolher-pasta))
  (if (not pasta)
    (setq pasta (getstring T "\nDigite o caminho da pasta com os DWGs: "))
  )
  (setq pasta (vl-string-right-trim "\\/" pasta))

  (cond
    ((or (= pasta "") (not (vl-file-directory-p pasta)))
     (princ "\nPasta invalida. Cancelado."))

    ((not (setq arqs (vl-directory-files pasta "*.dwg" 1)))
     (princ "\nNenhum arquivo DWG encontrado nessa pasta."))

    (t
     ;; lista de desenhos abertos nesta sessao
     (vlax-for d docs
       (setq abertos (cons (cons (strcase (vla-get-fullname d)) d) abertos))
     )

     (setq arqs   (vl-sort arqs '<)
           nTotal (length arqs)
           nOk 0 nJa 0 nSem 0 nAb 0 nErr 0)

     (princ (strcat "\n" (itoa nTotal) " arquivo(s) DWG encontrados. Processando..."))

     (foreach a arqs
       (setq caminho (strcat pasta "\\" a))
       (princ (strcat "\n  " a " ... "))
       (setq r (vl-catch-all-apply 'lw:processar (list caminho abertos)))
       (if (vl-catch-all-error-p r)
         (setq r (cons "ERRO" (strcat "Erro inesperado: " (vl-catch-all-error-message r))))
       )
       (cond ((= (car r) "OK")     (setq nOk  (1+ nOk)))
             ((= (car r) "JA")     (setq nJa  (1+ nJa)))
             ((= (car r) "SEM")    (setq nSem (1+ nSem)))
             ((= (car r) "ABERTO") (setq nAb  (1+ nAb)))
             (t                    (setq nErr (1+ nErr)))
       )
       (princ (car r))
       (setq res (cons (list (car r) a (cdr r)) res))
     )
     (setq res (reverse res))

     ;; ---------------- monta o log ----------------
     (setq linhas
       (append
         (list
           (strcat "LOG - TROCA DE LINEWEIGHT DA LAYER " *lw:layer*)
           (lw:linha)
           (strcat "Data/hora ........: " (menucmd "M=$(edtime,$(getvar,DATE),DD/MO/YYYY HH:MM:SS)"))
           (strcat "Pasta ............: " pasta)
           (strcat "Layer procurada ..: " *lw:layer*)
           (strcat "Novo lineweight ..: " (lw:lw->txt *lw:lw*))
           ""
           "RESUMO"
           (lw:linha)
           (strcat "Arquivos DWG na pasta ...............: " (itoa nTotal))
           (strcat "Arquivos COM a layer ................: " (itoa (+ nOk nJa nAb)))
           (strcat "   - alterados e salvos .............: " (itoa nOk))
           (strcat "   - ja estavam no valor novo .......: " (itoa nJa))
           (strcat "   - abertos no Civil 3D (salvar) ...: " (itoa nAb))
           (strcat "Arquivos SEM a layer ................: " (itoa nSem))
           (strcat "Arquivos com ERRO ...................: " (itoa nErr))
         )
         (lw:secao "ARQUIVOS COM ERRO" "ERRO" res)
         (lw:secao "ARQUIVOS SEM A LAYER" "SEM" res)
         (lw:secao "ABERTOS NO CIVIL 3D - ALTERADOS, MAS PRECISAM SER SALVOS" "ABERTO" res)
         (lw:secao "ALTERADOS COM SUCESSO" "OK" res)
         (lw:secao (strcat "JA ESTAVAM EM " (lw:lw->txt *lw:lw*)) "JA" res)
       )
     )

     (setq stamp   (menucmd "M=$(edtime,$(getvar,DATE),YYYYMODD_HHMMSS)")
           logpath (strcat pasta "\\LOG_LINEWEIGHT_" stamp ".txt"))
     (if (not (setq f (open logpath "w")))
       (setq logpath (strcat (getvar "TEMPPREFIX") "LOG_LINEWEIGHT_" stamp ".txt")
             f       (open logpath "w"))
     )

     (princ "\n")
     (princ (strcat "\nCom a layer: " (itoa (+ nOk nJa nAb))
                    " | Sem a layer: " (itoa nSem)
                    " | Erros: " (itoa nErr)
                    " | Total: " (itoa nTotal)))
     (if f
       (progn
         (foreach l linhas (write-line l f))
         (close f)
         (setq f nil)
         (princ (strcat "\nLog salvo em: " logpath))
         (startapp "notepad" (strcat "\"" logpath "\""))
       )
       (princ "\nNao foi possivel gravar o arquivo de log.")
     )
    )
  )
  (princ)
)

(princ "\nbatch_layer_lineweight carregado. Digite TROCALW para executar.")
(princ)
