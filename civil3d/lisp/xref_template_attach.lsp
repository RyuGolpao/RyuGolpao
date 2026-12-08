;;; ==========================================================================
;;; xref_template_attach.lsp
;;; 1) Anexa um desenho TEMPLATE (ex.: ortofotos + base do projeto) como XREF
;;;    em modo Sobrepor (Overlay), em 0,0,0, escala 1, rotacao 0, na camada
;;;    XREF_TEMPLATE e enviado para tras (para a ortofoto nao cobrir as linhas).
;;; 2) Tenta definir o sistema de coordenadas do desenho
;;;    (Drawing Settings / MAPCSASSIGN).
;;;
;;; Uso: (anexar-template "C:/CAD/projeto/TEMPLATE.dwg" "TEMPLATE" "CODIGO-DO-SISTEMA")
;;;      - o 2o argumento e o nome do XREF (= nome do arquivo sem .dwg)
;;;      - o 3o argumento pode ser nil para nao mexer no sistema de coordenadas
;;;        (ex. de codigo da biblioteca do Map/Civil 3D: "SA-SIR-23S")
;;; Se o XREF ja existir no desenho, ele NAO e anexado de novo.
;;;
;;; Comando interativo: ANEXARTEMPLATE
;;; Em lote: use batch/batch_xref_template_attach.bat
;;; ==========================================================================

(defun anexar-template (tpl xname cs / oldlay oldcmd oldosm)
  (setq oldcmd (getvar "CMDECHO")
        oldlay (getvar "CLAYER")
        oldosm (getvar "OSMODE"))
  (setvar "CMDECHO" 0)
  (setvar "OSMODE" 0)
  (command "_.UCS" "_W")

  ;; ---------- 1) XREF ----------
  (cond
    ((tblsearch "BLOCK" xname)
     (princ (strcat "\nXREF " xname " ja existe neste desenho - nao anexado de novo.")))
    ((not (findfile tpl))
     (princ (strcat "\nERRO: template nao encontrado: " tpl)))
    (T
     (setvar "INSUNITS" 6) ; metros
     (command "_.-LAYER" "_M" "XREF_TEMPLATE" "")
     (command "_.-XREF" "_O" tpl '(0.0 0.0 0.0) 1.0 1.0 0.0)
     (if (tblsearch "BLOCK" xname)
       (progn
         (command "_.DRAWORDER" (entlast) "" "_B")
         (princ (strcat "\nXREF " xname " anexado em 0,0,0 na camada XREF_TEMPLATE.")))
       (princ "\nERRO: falha ao anexar o XREF."))
     (setvar "CLAYER" oldlay)))

  ;; ---------- 2) Sistema de coordenadas ----------
  (if cs
    (cond
      ((and ade_projsetwscode (ade_projsetwscode cs))
       (princ (strcat "\nSistema de coordenadas definido: " cs)))
      (ade_projsetwscode
       (princ (strcat "\nERRO: nao consegui definir o sistema " cs " - confira o codigo.")))
      (T
       (princ "\nAVISO: funcao de sistema de coordenadas indisponivel aqui - definir pelo Civil 3D."))))

  (setvar "OSMODE" oldosm)
  (setvar "CMDECHO" oldcmd)
  (princ)
)

;;; Comando interativo para testar dentro do Civil 3D: ANEXARTEMPLATE
(defun c:ANEXARTEMPLATE ( / tpl xname cs)
  (setq tpl (getfiled "Selecione o TEMPLATE" "" "dwg" 0))
  (if tpl
    (progn
      (setq xname (vl-filename-base tpl))
      (setq cs (getstring "\nCodigo do sistema de coordenadas (Enter = nao alterar): "))
      (if (= cs "") (setq cs nil))
      (anexar-template tpl xname cs)))
  (princ)
)

(princ "\nxref_template_attach carregado. Digite ANEXARTEMPLATE ou use (anexar-template ...).")
(princ)
