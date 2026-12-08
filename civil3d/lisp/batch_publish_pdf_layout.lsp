;;; ==========================================================================
;;; batch_publish_pdf_layout.lsp
;;; Gera um PDF separado do "Layout1" de cada DWG de uma pasta (igual ao
;;; PUBLISH, sem precisar abrir os desenhos) e grava um log.
;;; O nome do layout e os arquivos ignorados sao configuraveis abaixo.
;;;
;;; Como usar no Civil 3D:
;;;   1. APPLOAD  -> carregar este arquivo
;;;   2. Digitar o comando:  PDFLAYOUT1
;;;   3. Escolher a pasta com os DWGs
;;;
;;; Os PDFs vao para a subpasta "PDF" dentro da pasta dos DWGs, com o mesmo
;;; nome do DWG (ex: PRANCHA_01.dwg -> PDF\PRANCHA_01.pdf).
;;; O PDF usa a configuracao de pagina (Page Setup) salva no Layout1.
;;; ==========================================================================

(vl-load-com)

;;; ----------------------------- CONFIGURACAO ------------------------------
(setq *pdf:layout*   "Layout1")               ; layout a imprimir
(setq *pdf:subpasta* "PDF")                   ; pasta de saida (dentro da pasta dos DWGs)
(setq *pdf:ignorar*  "TEMPLATE*,XREF*")      ; arquivos que NAO serao impressos (curingas, maiusculas)
;;; -------------------------------------------------------------------------

(defun pdf:linha () "------------------------------------------------------------")

(defun pdf:escolher-pasta ( / sh fld self path)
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

;;; Confere se o DWG abre e se tem o layout. Retorna ("OK" . nomeDoLayout),
;;; ("SEM" . msg) ou ("ERRO" . msg)
(defun pdf:checar (caminho abertos / doc dbx r lay res)
  (setq doc (cdr (assoc (strcase caminho) abertos)))
  (if (not doc)
    (progn
      (setq dbx (vl-catch-all-apply 'vla-getinterfaceobject
                  (list (vlax-get-acad-object)
                        (strcat "ObjectDBX.AxDbDocument."
                                (substr (getvar "ACADVER") 1 2)))))
      (cond
        ((vl-catch-all-error-p dbx)
         (setq res (cons "ERRO" (strcat "Nao foi possivel iniciar o ObjectDBX: "
                                        (vl-catch-all-error-message dbx)))
               dbx nil))
        ((vl-catch-all-error-p (setq r (vl-catch-all-apply 'vla-open (list dbx caminho))))
         (setq res (cons "ERRO" (strcat "Nao foi possivel abrir o DWG (aberto por outra pessoa, "
                                        "corrompido ou versao mais nova?): "
                                        (vl-catch-all-error-message r)))))
        (t (setq doc dbx))
      )
    )
  )
  (if (not res)
    (setq res
      (if (vl-catch-all-error-p
            (setq lay (vl-catch-all-apply 'vla-item (list (vla-get-layouts doc) *pdf:layout*))))
        (cons "SEM" (strcat "O arquivo nao tem o layout " *pdf:layout*))
        (cons "OK" (vla-get-name lay))
      )
    )
  )
  (if (and dbx (not (vlax-object-released-p dbx))) (vlax-release-object dbx))
  res
)

;;; Grava o arquivo DSD (lista de pranchas do Publish)
;;; lista: ((arquivo.dwg caminhoCompleto nomeLayout caminhoPdf) ...)
(defun pdf:gravar-dsd (dsd lista saida / f)
  (if (setq f (open dsd "w"))
    (progn
      (foreach l '("[DWF6Version]" "Ver=1" "[DWF6MinorVersion]" "MinorVer=1")
        (write-line l f))
      (foreach x lista
        (write-line (strcat "[DWF6Sheet:" (vl-filename-base (car x)) "]") f)
        (write-line (strcat "DWG=" (cadr x)) f)
        (write-line (strcat "Layout=" (caddr x)) f)
        (write-line "Setup=" f)
        (write-line (strcat "OriginalSheetPath=" (cadr x)) f)
        (write-line "Has Plot Port=0" f)
        (write-line "Has3DDWF=0" f)
      )
      (write-line "[Target]" f)
      (write-line "Type=5" f)                       ; 5 = um PDF por prancha
      (write-line (strcat "DWF=" (nth 3 (car lista))) f)
      (write-line (strcat "OUT=" saida "\\") f)
      (write-line "PWD=" f)
      (foreach l '("[PdfOptions]"
                   "IncludeHyperlinks=TRUE"
                   "CreateBookmarks=FALSE"
                   "CaptureFontsInDrawing=TRUE"
                   "ConvertTextToGeometry=FALSE"
                   "VectorResolution=1200"
                   "RasterResolution=400"
                   "[AutoCAD Block Data]"
                   "IncludeLayer=TRUE"
                   "PromptForDwfName=FALSE"
                   "PromptForPwd=FALSE"
                   "NoOfCopies=1"
                   "PlotStampOn=FALSE"
                   "ViewFile=FALSE"
                   "JobID=0"
                   "SelectionSetName="
                   "AcadProfile="
                   "CategoryName="
                   "LogFilePath="
                   "IncludeLayerInfo=TRUE"
                   "LineMerge=FALSE"
                   "[SheetSet Properties]"
                   "IsSheetSet=FALSE"
                   "IsHomogeneous=FALSE"
                   "SheetSet Name="
                   "NoOfCopies=1"
                   "PlotStampOn=FALSE"
                   "ViewFile=FALSE"
                   "JobID=0"
                   "SelectionSetName="
                   "AcadProfile="
                   "CategoryName="
                   "LogFilePath="
                   "IncludeLayerInfo=TRUE"
                   "LineMerge=FALSE")
        (write-line l f))
      (close f)
      T
    )
  )
)

(defun pdf:secao (titulo status res / l)
  (setq l (vl-remove-if-not '(lambda (x) (= (car x) status)) res))
  (if l
    (append
      (list "" (strcat titulo " (" (itoa (length l)) ")") (pdf:linha))
      (mapcar '(lambda (x) (strcat "  " (cadr x) "  ->  " (caddr x))) l)
    )
  )
)

;;; ------------------------------- COMANDO ---------------------------------
(defun c:PDFLAYOUT1 ( / *error* docs abertos pasta saida arqs caminho r pdf alt
                        lista res dsd bgp fdia nTotal nOk nSem nErr nIgn
                        linhas stamp logpath f)

  (defun *error* (msg)
    (if f (close f))
    (if bgp (setvar "BACKGROUNDPLOT" bgp))
    (if fdia (setvar "FILEDIA" fdia))
    (if (not (wcmatch (strcase msg) "*BREAK*,*CANCEL*,*EXIT*"))
      (princ (strcat "\nErro: " msg))
    )
    (princ)
  )

  (setq docs (vla-get-documents (vlax-get-acad-object)))
  (setq pasta (pdf:escolher-pasta))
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
     (setq saida (strcat pasta "\\" *pdf:subpasta*))
     (if (not (vl-file-directory-p saida)) (vl-mkdir saida))

     (vlax-for d docs
       (setq abertos (cons (cons (strcase (vla-get-fullname d)) d) abertos))
     )

     (setq arqs (vl-sort arqs '<)
           nTotal (length arqs))

     ;; ---------- 1) conferencia dos arquivos ----------
     (princ (strcat "\nConferindo " (itoa nTotal) " arquivo(s)..."))
     (foreach a arqs
       (setq caminho (strcat pasta "\\" a))
       (if (wcmatch (strcase a) *pdf:ignorar*)
         (setq res (cons (list "IGN" a "Ignorado (arquivo de template/xref)") res))
         (progn
           (setq r (vl-catch-all-apply 'pdf:checar (list caminho abertos)))
           (if (vl-catch-all-error-p r)
             (setq r (cons "ERRO" (strcat "Erro inesperado: " (vl-catch-all-error-message r))))
           )
           (if (= (car r) "OK")
             (progn
               (setq pdf (strcat saida "\\" (vl-filename-base a) ".pdf"))
               ;; apaga PDF antigo para nao confundir com o novo
               (if (and (findfile pdf) (not (vl-file-delete pdf)))
                 (setq res (cons (list "ERRO" a "PDF antigo esta aberto em outro programa - feche o leitor de PDF") res))
                 (setq lista (cons (list a caminho (cdr r) pdf) lista))
               )
             )
             (setq res (cons (list (car r) a (cdr r)) res))
           )
         )
       )
     )

     ;; ---------- 2) publish ----------
     (if lista
       (progn
         (setq lista (reverse lista)
               dsd   (strcat (getvar "TEMPPREFIX") "PDF_Layout1_lote.dsd"))
         (if (pdf:gravar-dsd dsd lista saida)
           (progn
             (princ (strcat "\nImprimindo " (itoa (length lista)) " PDF(s)... aguarde."))
             (setq bgp (getvar "BACKGROUNDPLOT")
                   fdia (getvar "FILEDIA"))
             (setvar "BACKGROUNDPLOT" 0)            ; publish em primeiro plano
             (setvar "FILEDIA" 0)                   ; sem janela de selecao de arquivo
             (command "_.-PUBLISH" dsd)
             (while (> (getvar "CMDACTIVE") 0) (command ""))
             (setvar "BACKGROUNDPLOT" bgp)
             (setvar "FILEDIA" fdia)
             (setq bgp nil fdia nil)

             ;; ---------- 3) confere os PDFs gerados ----------
             (foreach x lista
               (setq pdf (nth 3 x)
                     alt (strcat saida "\\" (vl-filename-base (car x)) "-" (caddr x) ".pdf"))
               ;; se o Publish usou o nome "DWG-Layout1.pdf", renomeia
               (if (and (not (findfile pdf)) (findfile alt))
                 (vl-file-rename alt pdf)
               )
               (if (findfile pdf)
                 (setq res (cons (list "OK" (car x) (strcat "PDF gerado: " (vl-filename-base pdf) ".pdf")) res))
                 (setq res (cons (list "ERRO" (car x)
                                       (strcat "Publish nao gerou o PDF - confira o Page Setup do "
                                               (caddr x) " (impressora/papel)"))
                                 res))
               )
             )
           )
           (foreach x lista
             (setq res (cons (list "ERRO" (car x) "Nao foi possivel gravar o arquivo DSD na pasta temporaria") res))
           )
         )
       )
     )

     ;; ---------- 4) log ----------
     (setq res (vl-sort res '(lambda (a b) (< (strcase (cadr a)) (strcase (cadr b))))))
     (setq nOk 0 nSem 0 nErr 0 nIgn 0)
     (foreach x res
       (cond ((= (car x) "OK")  (setq nOk  (1+ nOk)))
             ((= (car x) "SEM") (setq nSem (1+ nSem)))
             ((= (car x) "IGN") (setq nIgn (1+ nIgn)))
             (t                 (setq nErr (1+ nErr))))
     )

     (setq linhas
       (append
         (list
           (strcat "LOG - PDF DO " (strcase *pdf:layout*) " EM LOTE")
           (pdf:linha)
           (strcat "Data/hora ........: " (menucmd "M=$(edtime,$(getvar,DATE),DD/MO/YYYY HH:MM:SS)"))
           (strcat "Pasta dos DWGs ...: " pasta)
           (strcat "Pasta dos PDFs ...: " saida)
           ""
           "RESUMO"
           (pdf:linha)
           (strcat "Arquivos DWG na pasta ...........: " (itoa nTotal))
           (strcat "PDFs gerados ....................: " (itoa nOk))
           (strcat "Sem o " *pdf:layout* " ..................: " (itoa nSem))
           (strcat "Com erro ........................: " (itoa nErr))
           (strcat "Ignorados (template) ............: " (itoa nIgn))
         )
         (pdf:secao "ARQUIVOS COM ERRO" "ERRO" res)
         (pdf:secao (strcat "ARQUIVOS SEM O " (strcase *pdf:layout*)) "SEM" res)
         (pdf:secao "PDFs GERADOS" "OK" res)
         (pdf:secao "IGNORADOS" "IGN" res)
       )
     )

     (setq stamp   (menucmd "M=$(edtime,$(getvar,DATE),YYYYMODD_HHMMSS)")
           logpath (strcat saida "\\LOG_PDF_" stamp ".txt"))
     (if (not (setq f (open logpath "w")))
       (setq logpath (strcat (getvar "TEMPPREFIX") "LOG_PDF_" stamp ".txt")
             f       (open logpath "w"))
     )
     (princ (strcat "\nPDFs gerados: " (itoa nOk) " | Sem " *pdf:layout* ": " (itoa nSem)
                    " | Erros: " (itoa nErr) " | Ignorados: " (itoa nIgn)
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

(princ "\nbatch_publish_pdf_layout carregado. Digite PDFLAYOUT1 para executar.")
(princ)
