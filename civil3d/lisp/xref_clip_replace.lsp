;;; ====================================================================
;;; xref_clip_replace.lsp
;;;
;;; Troca blocos/XREFs antigos recortados por XCLIP por um XREF novo (TEMPLATE),
;;; mantendo o mesmo recorte. Para cada bloco da lista *AX:NOMES* no Model:
;;;   1. XCLIP > generate Polyline  -> polilinha na layer *AX:LAYER*
;;;   2. Anexa o TEMPLATE.dwg como XREF (Attachment)
;;;   3. XCLIP no XREF novo > Select polyline (usa a polilinha do passo 1)
;;;   4. Apaga o bloco antigo
;;;
;;; Funciona no Civil 3D normal e no accoreconsole (nao usa ActiveX/vla).
;;;
;;; Teste manual dentro do Civil 3D:  APPLOAD neste arquivo e rode TROCAXREF
;;; Em lote: use batch/batch_xref_clip_replace.bat
;;; ====================================================================

;;; ------------------------- CONFIGURACAO -----------------------------
;; Nomes EXATOS dos blocos/XREFs antigos que serao trocados (maiusculas ou minusculas)
(setq *AX:NOMES*
  '("XREF-RODOVIA_000+000_010+000_LOTE00-TOPO"
    "XREF-RODOVIA_010+000_020+000_LOTE00-TOPO"))

(setq *AX:LAYER*     "_Perimetro-XCLIP")   ; layer da polilinha do recorte
(setq *AX:COR-LAYER* 1)          ; cor da layer nova (1 = vermelho)

;; "ORIGINAL" = XREF novo fica com a mesma posicao/escala/rotacao do bloco apagado
;; "ORIGEM"   = XREF novo em 0,0,0, escala 1, rotacao 0
(setq *AX:POSICAO*   "ORIGEM")

;; "AUTO" = copia o modo do recorte original (normal ou invertido)
;; "SIM"  = sempre recorte invertido (esconde o que fica DENTRO da polilinha)
;; "NAO"  = sempre recorte normal   (mostra so o que fica DENTRO da polilinha)
(setq *AX:INVERTER*  "AUTO")

;; Caminho gravado no XREF: 0 = sem caminho, 1 = relativo, 2 = completo
(setq *AX:REFPATH*   1)
;;; --------------------------------------------------------------------


;;; ---------- utilitarios ----------
(defun ax:agora ( / d)
  (setq d (rtos (getvar "CDATE") 2 6))
  (if (not (wcmatch d "*.*")) (setq d (strcat d ".")))
  (while (< (strlen d) 15) (setq d (strcat d "0")))
  (strcat (substr d 1 4) "-" (substr d 5 2) "-" (substr d 7 2) " "
          (substr d 10 2) ":" (substr d 12 2) ":" (substr d 14 2)))

(defun ax:log (msg / f)
  (princ (strcat "\n[AUTOMACAO] " msg))
  (if (and *AX:LOGFILE* (setq f (open *AX:LOGFILE* "a")))
    (progn
      (write-line (strcat (ax:agora) " | " (getvar "DWGNAME") " | " msg) f)
      (close f)))
  (princ))

;; Se algum comando ficou esperando resposta, cancela. Retorna T se estava tudo limpo.
(defun ax:cancela-pendente ( / limpo n)
  (setq limpo (= 0 (logand (getvar "CMDACTIVE") 1)) n 0)
  (while (and (> (logand (getvar "CMDACTIVE") 1) 0) (< n 10))
    (command)
    (setq n (1+ n)))
  limpo)

(defun ax:restaura (lst)
  (foreach p lst (if (cdr p) (setvar (car p) (cdr p)))))


;;; ---------- dicionarios / recorte ----------
(defun ax:xdict (e / r)
  (if (setq r (member '(102 . "{ACAD_XDICTIONARY") (entget e)))
    (cdr (cadr r))))

;; T se a referencia tem um contorno de XCLIP
(defun ax:tem-clip-p (e / xd f)
  (and (setq xd (ax:xdict e))
       (setq f (dictsearch xd "ACAD_FILTER"))
       (dictsearch (cdr (assoc -1 f)) "SPATIAL")
       T))

;; Procura a marca de "recorte invertido" nos dicionarios do bloco
(defun ax:marca-invertido-p (dados / txt flag)
  (foreach p dados
    (if (and (= (type (cdr p)) 'STR) (wcmatch (strcase (cdr p)) "*INVERTEDCLIP*"))
      (setq txt T))
    (if (and (= (car p) 290) (cdr p) (/= (cdr p) 0))
      (setq flag T)))
  (and txt flag))

(defun ax:busca-invertido (obj prof / dados achou)
  (if (and obj (< prof 8) (not (member obj *ax:visitados*)))
    (progn
      (setq *ax:visitados* (cons obj *ax:visitados*)
            dados (entget obj))
      (if (ax:marca-invertido-p dados) (setq achou T))
      (foreach p dados
        (if (and (not achou) (member (car p) '(350 360)))
          (if (ax:busca-invertido (cdr p) (1+ prof)) (setq achou T))))
      achou)))

(defun ax:clip-invertido-p (e)
  (setq *ax:visitados* nil)
  (ax:busca-invertido (ax:xdict e) 0))


;;; ---------- layers ----------
(defun ax:garante-layer (nome cor)
  (if (not (tblsearch "LAYER" nome))
    (entmake (list '(0 . "LAYER")
                   '(100 . "AcDbSymbolTableRecord")
                   '(100 . "AcDbLayerTableRecord")
                   (cons 2 nome) '(70 . 0) (cons 62 cor) '(6 . "Continuous")))))

(defun ax:muda-layer (e nome / d)
  (setq d (entget e))
  (entmod (subst (cons 8 nome) (assoc 8 d) d))
  (entupd e))

(defun ax:layer-travado-p (lay / r)
  (and (setq r (tblsearch "LAYER" lay))
       (= 4 (logand 4 (cdr (assoc 70 r))))))

(defun ax:trava-layer (lay travar / e d f)
  (if (setq e (tblobjname "LAYER" lay))
    (progn
      (setq d (entget e)
            f (cdr (assoc 70 d))
            f (if travar (logior f 4) (logand f (~ 4))))
      (entmod (subst (cons 70 f) (assoc 70 d) d)))))


;;; ---------- passos do fluxo ----------
(defun ax:blocos-alvo ( / ss i e nome alvos res)
  (setq alvos (mapcar 'strcase *AX:NOMES*))
  (if (setq ss (ssget "_X" '((0 . "INSERT") (410 . "Model"))))
    (repeat (setq i (sslength ss))
      (setq e    (ssname ss (setq i (1- i)))
            nome (cdr (assoc 2 (entget e))))
      (if (member (strcase nome) alvos) (setq res (cons e res)))))
  res)

;; Passo 1: XCLIP > generate Polyline
(defun ax:gerar-pline (blk / antes nova)
  (setq antes (entlast))
  (command "_.XCLIP" (ssadd blk) "" "_P")
  (ax:cancela-pendente)
  (setq nova (entlast))
  (if (and nova
           (not (eq nova antes))
           (wcmatch (cdr (assoc 0 (entget nova))) "*POLYLINE"))
    nova))

;; Passo 2: anexa o TEMPLATE como XREF (Attachment)
(defun ax:anexar (caminho / antes novo)
  (setq antes (entlast))
  (command "_.-XREF" "_A" caminho "_non" '(0.0 0.0 0.0) 1.0 1.0 0.0)
  (ax:cancela-pendente)
  (setq novo (entlast))
  (if (and novo
           (not (eq novo antes))
           (= (cdr (assoc 0 (entget novo))) "INSERT"))
    novo))

(defun ax:copia-posicao (de para / dd dp)
  (setq dd (entget de) dp (entget para))
  (foreach c '(10 41 42 43 50 210)
    (if (assoc c dd)
      (setq dp (if (assoc c dp)
                 (subst (assoc c dd) (assoc c dp) dp)
                 (append dp (list (assoc c dd)))))))
  (entmod dp)
  (entupd para))

;; Passo 3: XCLIP no XREF novo > Select polyline
(defun ax:recortar (xr pl inv)
  (command "_.XCLIP" (ssadd xr) "" "_N")
  (if inv (command "_I"))
  (command "_S" pl)
  (ax:cancela-pendente))

;; Fluxo completo para um bloco. Retorna T se trocou.
(defun ax:troca (blk template lay / nome inv pl xr)
  (setq nome (cdr (assoc 2 (entget blk))))
  (cond
    ((not (ax:tem-clip-p blk))
     (ax:log (strcat "IGNORADO, bloco sem XCLIP: " nome))
     nil)
    ((not (setq pl (ax:gerar-pline blk)))
     (ax:log (strcat "ERRO ao gerar a polilinha do XCLIP: " nome))
     nil)
    (T
     (ax:muda-layer pl *AX:LAYER*)
     (setq inv (cond ((= (strcase *AX:INVERTER*) "SIM") T)
                     ((= (strcase *AX:INVERTER*) "NAO") nil)
                     (T (ax:clip-invertido-p blk))))
     (if (not (setq xr (ax:anexar template)))
       (progn
         (ax:log (strcat "ERRO ao anexar o TEMPLATE. Bloco antigo mantido: " nome))
         nil)
       (progn
         (if (= (strcase *AX:POSICAO*) "ORIGINAL") (ax:copia-posicao blk xr))
         (ax:muda-layer xr lay)
         (ax:recortar xr pl inv)
         (if (ax:tem-clip-p xr)
           (progn
             (entdel blk)
             (ax:log (strcat "OK: " nome " trocado pelo XREF"
                             (if inv " (recorte invertido)" " (recorte normal)")))
             T)
           (progn
             (ax:log (strcat "ERRO no XCLIP do XREF novo. Bloco antigo mantido: " nome))
             nil)))))))

;; Protege contra layer travada e erros inesperados
(defun ax:processa-bloco (blk template / lay trav r)
  (setq lay  (cdr (assoc 8 (entget blk)))
        trav (ax:layer-travado-p lay))
  (if trav (ax:trava-layer lay nil))
  (setq r (vl-catch-all-apply 'ax:troca (list blk template lay)))
  (if trav (ax:trava-layer lay T))
  (if (vl-catch-all-error-p r)
    (progn
      (ax:cancela-pendente)
      (ax:log (strcat "ERRO inesperado: " (vl-catch-all-error-message r)))
      nil)
    r))


;;; ---------- ponto de entrada ----------
;;; template = caminho completo do TEMPLATE.dwg
;;; logfile  = arquivo de log (ou nil)
(defun ax:processar (template logfile / *error* velhos blocos ok falhas aba)
  (setq *AX:LOGFILE* logfile
        *AX:ALTEROU* nil
        velhos (mapcar '(lambda (v) (cons v (getvar v)))
                       '("CMDECHO" "OSMODE" "REFPATHTYPE")))
  (defun *error* (m)
    (ax:cancela-pendente)
    (if (and aba (/= (getvar "CTAB") aba)) (setvar "CTAB" aba))
    (ax:restaura velhos)
    (ax:log (strcat "ERRO GERAL: " m))
    (princ))
  (setvar "CMDECHO" 0)
  ;; O DWG pode abrir numa aba de Layout: a selecao e o XREF precisam do Model
  (setq aba (getvar "CTAB"))
  (if (/= (strcase aba) "MODEL") (setvar "CTAB" "Model"))
  (setvar "OSMODE" 0)
  (if (getvar "REFPATHTYPE") (setvar "REFPATHTYPE" *AX:REFPATH*))
  (command "_.UCS" "_W")
  (cond
    ((not (findfile template))
     (ax:log (strcat "ERRO: TEMPLATE nao encontrado: " template)))
    ((not (setq blocos (ax:blocos-alvo)))
     (ax:log "Nenhum bloco alvo encontrado. Nada alterado."))
    (T
     (ax:garante-layer *AX:LAYER* *AX:COR-LAYER*)
     (setq ok 0 falhas 0)
     (foreach b blocos
       (if (ax:processa-bloco b template)
         (setq ok (1+ ok))
         (setq falhas (1+ falhas))))
     (if (> ok 0) (setq *AX:ALTEROU* T))
     (ax:log (strcat "Resumo: " (itoa ok) " trocado(s), "
                     (itoa falhas) " com problema."))))
  (command "_.UCS" "_P")
  (if (/= (getvar "CTAB") aba) (setvar "CTAB" aba))
  (ax:restaura velhos)
  (princ))

;;; Comando para testar no desenho aberto (nao salva nada sozinho)
(defun c:TROCAXREF ( / tpl)
  (if (setq tpl (getfiled "Selecione o TEMPLATE.dwg" (getvar "DWGPREFIX") "dwg" 0))
    (ax:processar tpl nil))
  (princ))

(princ "\nxref_clip_replace carregado. Comando de teste: TROCAXREF")
(princ)
