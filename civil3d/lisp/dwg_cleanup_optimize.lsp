;;; ==========================================================================
;;;  dwg_cleanup_optimize.lsp  -  Deixar leve o DWG exportado do Civil 3D
;;;
;;;  Comandos:
;;;    DIAGPESO  -> diagnostico: mostra o que esta pesando no arquivo
;;;                 (gera tambem <NomeDoDWG>_DIAG.txt)
;;;    LIMPADWG  -> limpeza segura: Regapps, Purge geral, geometria de
;;;                 comprimento zero, textos vazios, dados DGN orfaos,
;;;                 lista de escalas e AUDIT
;;;    HACHLEVE  -> refaz as hachuras SOLID com menos vertices:
;;;                 1) hachura com muitos contornos (triangulos) -> une tudo
;;;                 2) remove vertices alinhados / quase alinhados
;;;
;;;  LIMPADWG e HACHLEVE ficam num unico UNDO (U desfaz tudo).
;;; ==========================================================================
(vl-load-com)

;;; ====================== Utilitarios comuns ======================

(defun al:out (txt)
  (princ (strcat "\n" txt))
  (if *al:f* (write-line txt *al:f*))
)

(defun al:int (n / s r)
  (setq s (itoa (fix n)) r "")
  (while (> (strlen s) 3)
    (setq r (strcat "." (substr s (- (strlen s) 2)) r)
          s (substr s 1 (- (strlen s) 3)))
  )
  (strcat s r)
)

(defun al:pad (s n)
  (while (< (strlen s) n) (setq s (strcat s " ")))
  s
)

(defun al:inc (k v lst / x)
  (if (setq x (assoc k lst))
    (subst (cons k (+ (cdr x) v)) x lst)
    (cons (cons k v) lst)
  )
)

(defun al:tblcount (tbl / r n)
  (setq n 0 r (tblnext tbl T))
  (while r (setq n (1+ n) r (tblnext tbl)))
  n
)

(defun al:dictcount (name / d)
  (if (setq d (dictsearch (namedobjdict) name))
    (length (vl-remove-if-not '(lambda (x) (= (car x) 3)) d))
    0
  )
)

;; Escapa curingas para usar nome em filtro do ssget
(defun al:esc (s / r c i)
  (setq r "" i 1)
  (while (<= i (strlen s))
    (setq c (substr s i 1))
    (if (vl-string-search c "#@.*?~[]-,`") (setq r (strcat r "`" c)) (setq r (strcat r c)))
    (setq i (1+ i))
  )
  r
)

;; Executa comando token a token e garante que ele termine
;; (sem apply / vl-catch-all-apply: no AutoCAD 2015+ isso da
;;  "bad order function: COMMAND")
(defun al:cmd (lst)
  (foreach x lst (command x))
  (al:fim-cmd)
)

;; Se sobrou comando aberto (opcao inexistente nesta versao), cancela
(defun al:fim-cmd ()
  (repeat 5 (if (> (getvar "CMDACTIVE") 0) (command)))
)

;; Total de arestas/vertices do contorno de uma hachura (soma dos codigos 93)
(defun al:arestas (e / n)
  (setq n 0)
  (foreach x (entget e) (if (= (car x) 93) (setq n (+ n (cdr x)))))
  n
)

;;; ====================== DIAGPESO ======================
(defun c:DIAGPESO (/ *error* ss i e ed typ tipos verts hats n blks r nm c bl ins
                     nApp nLay nLty nBlk nAnon nEsc nDgn nGrp tot path dicas x)
  (defun *error* (m)
    (if *al:f* (progn (close *al:f*) (setq *al:f* nil)))
    (if (not (wcmatch (strcase m) "*BREAK*,*CANCEL*,*EXIT*")) (princ (strcat "\nErro: " m)))
    (princ)
  )
  (princ "\nAnalisando o desenho, aguarde...")

  ;; ---- Entidades do Model ----
  (setq tot 0)
  (if (setq ss (ssget "_X" '((410 . "Model"))))
    (progn
      (setq i 0 tot (sslength ss))
      (repeat tot
        (setq e (ssname ss i) i (1+ i) ed (entget e) typ (cdr (assoc 0 ed)))
        (setq tipos (al:inc typ 1 tipos))
        (cond
          ((= typ "HATCH")
           (setq n (al:arestas e)
                 verts (al:inc typ n verts)
                 hats (cons (list n (cdr (assoc 5 ed)) (cdr (assoc 8 ed)) (cdr (assoc 91 ed))) hats)))
          ((= typ "LWPOLYLINE")
           (setq verts (al:inc typ (cdr (assoc 90 ed)) verts)))
          ((= typ "POLYLINE")
           (setq n (vl-catch-all-apply 'vlax-curve-getEndParam (list e)))
           (if (numberp n) (setq verts (al:inc typ (fix (1+ n)) verts))))
        )
      )
    )
  )
  (setq tipos (vl-sort tipos '(lambda (a b) (> (cdr a) (cdr b)))))
  (setq hats (vl-sort hats '(lambda (a b) (> (car a) (car b)))))

  ;; ---- Blocos ----
  (setq nBlk 0 nAnon 0 r (tblnext "BLOCK" T))
  (while r
    (setq nm (cdr (assoc 2 r)) e (cdr (assoc -2 r)) c 0)
    (if (not (wcmatch (strcase nm) "`*MODEL_SPACE,`*PAPER_SPACE*"))
      (progn
        (while e (setq c (1+ c) e (entnext e)))
        (setq nBlk (1+ nBlk) blks (cons (cons nm c) blks))
        (if (= (substr nm 1 1) "*") (setq nAnon (1+ nAnon)))
      )
    )
    (setq r (tblnext "BLOCK"))
  )
  (setq blks (vl-sort blks '(lambda (a b) (> (cdr a) (cdr b)))))

  ;; ---- Tabelas e dicionarios ----
  (setq nApp (al:tblcount "APPID")
        nLay (al:tblcount "LAYER")
        nLty (al:tblcount "LTYPE")
        nEsc (al:dictcount "ACAD_SCALELIST")
        nDgn (al:dictcount "ACAD_DGNLINESTYLECOMP")
        nGrp (al:dictcount "ACAD_GROUP"))

  ;; ---- Relatorio ----
  (setq path (strcat (getvar "DWGPREFIX") (vl-filename-base (getvar "DWGNAME")) "_DIAG.txt")
        *al:f* (open path "w"))
  (al:out "==================================================")
  (al:out (strcat "DIAGNOSTICO - " (getvar "DWGNAME")))
  (al:out "==================================================")
  (al:out (strcat "Entidades no Model: " (al:int tot)))
  (al:out "")
  (al:out "TIPO                     QTDE        VERTICES/ARESTAS")
  (foreach x tipos
    (al:out (strcat (al:pad (car x) 25) (al:pad (al:int (cdr x)) 12)
                    (if (assoc (car x) verts) (al:int (cdr (assoc (car x) verts))) "")))
  )
  (if hats
    (progn
      (al:out "")
      (al:out "HACHURAS MAIS PESADAS (arestas | contornos | layer | handle)")
      (setq i 0)
      (foreach x hats
        (if (< i 8)
          (al:out (strcat "  " (al:pad (al:int (car x)) 12)
                          (al:pad (al:int (cadddr x)) 10)
                          (al:pad (caddr x) 30) (cadr x))))
        (setq i (1+ i))
      )
    )
  )
  (al:out "")
  (al:out "BLOCOS MAIS PESADOS (entidades dentro | insercoes | nome)")
  (setq i 0)
  (foreach x blks
    (if (< i 8)
      (progn
        (setq ins (ssget "_X" (list '(0 . "INSERT") (cons 2 (al:esc (car x))))))
        (al:out (strcat "  " (al:pad (al:int (cdr x)) 12)
                        (al:pad (if ins (al:int (sslength ins)) "0") 10)
                        (car x)))
      )
    )
    (setq i (1+ i))
  )
  (al:out "")
  (al:out (strcat "Blocos definidos     : " (al:int nBlk) "  (anonimos: " (al:int nAnon) ")"))
  (al:out (strcat "Layers               : " (al:int nLay)))
  (al:out (strcat "Tipos de linha       : " (al:int nLty)))
  (al:out (strcat "Regapps (APPID)      : " (al:int nApp)))
  (al:out (strcat "Lista de escalas     : " (al:int nEsc)))
  (al:out (strcat "Dados DGN            : " (al:int nDgn)))
  (al:out (strcat "Grupos               : " (al:int nGrp)))

  ;; ---- Dicas ----
  (al:out "")
  (al:out "---------------- O QUE FAZER ----------------")
  (setq dicas 0)
  (defun dg:dica (txt) (setq dicas (1+ dicas)) (al:out (strcat "> " txt)))
  (if (assoc "SOLID" tipos)
    (dg:dica (strcat (al:int (cdr (assoc "SOLID" tipos))) " SOLIDs ainda no desenho -> rode SOL2HACH.")))
  (if (and (assoc "HATCH" verts) (> (cdr (assoc "HATCH" verts)) 100000))
    (dg:dica "Hachuras com muitas arestas -> rode HACHLEVE."))
  (if (and hats (> (cadddr (car hats)) 50))
    (dg:dica "Existem hachuras com centenas de contornos (triangulos) -> HACHLEVE une esses contornos."))
  (if (and (assoc "3DFACE" tipos) (> (cdr (assoc "3DFACE" tipos)) 2000))
    (dg:dica "Muitas 3DFACE = triangulos da TIN exportados. Se nao precisa deles, apague (ou congele a layer)."))
  (if (and (assoc "LINE" tipos) (> (cdr (assoc "LINE" tipos)) 50000))
    (dg:dica "Muitas LINEs - verifique se sao triangulos/grade da superficie exportados e apague se nao precisar."))
  (if (and (assoc "POLYLINE" verts) (> (cdr (assoc "POLYLINE" verts)) 300000))
    (dg:dica "Polilinhas 3D (curvas de nivel) muito densas - considere apagar as curvas que nao vai usar."))
  (if (assoc "ACAD_PROXY_ENTITY" tipos)
    (dg:dica "Existem objetos proxy - avalie apagar (sobras do Civil 3D)."))
  (if (> nApp 300) (dg:dica "Muitos Regapps -> rode LIMPADWG."))
  (if (> nEsc 40) (dg:dica "Lista de escalas inchada -> rode LIMPADWG."))
  (if (> nDgn 50) (dg:dica "Muitos dados DGN -> rode LIMPADWG (opcao de dados orfaos)."))
  (if (> nAnon 2000) (dg:dica "Muitos blocos anonimos (rotulos exportados) - LIMPADWG remove os nao usados."))
  (if (and blks (> (cdr (car blks)) 20000))
    (dg:dica (strcat "O bloco \"" (car (car blks)) "\" e muito pesado - verifique o que tem dentro.")))
  (if (= dicas 0) (al:out "Nada fora do normal encontrado nos contadores."))
  (al:out "")
  (al:out "Dica de visualizacao: FILLMODE 0 + REGEN desliga o preenchimento das")
  (al:out "hachuras enquanto voce trabalha (FILLMODE 1 + REGEN para voltar).")
  (al:out "==================================================")
  (if *al:f* (progn (close *al:f*) (setq *al:f* nil) (princ (strcat "\nRelatorio salvo em: " path))))
  (textscr)
  (princ)
)

;;; ====================== LIMPADWG ======================
(defun c:LIMPADWG (/ *error* doc ok antes depois cont)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
  (defun *error* (m)
    (setvar "CMDECHO" 1)
    (vla-EndUndoMark doc)
    (if (not (wcmatch (strcase m) "*BREAK*,*CANCEL*,*EXIT*")) (princ (strcat "\nErro: " m)))
    (princ)
  )
  (defun cont () (list (al:tblcount "APPID") (al:tblcount "BLOCK") (al:tblcount "LAYER")
                       (al:tblcount "LTYPE") (al:dictcount "ACAD_SCALELIST")
                       (al:dictcount "ACAD_DGNLINESTYLECOMP")))
  (princ "\nLIMPADWG remove itens NAO usados, reseta a lista de escalas e roda AUDIT.")
  (initget "Sim Nao")
  (setq ok (cond ((getkword "\nContinuar? [Sim/Nao] <Sim>: ")) ("Sim")))
  (if (= ok "Sim")
    (progn
      (vla-StartUndoMark doc)
      (setvar "CMDECHO" 0)
      (setq antes (cont))

      ;; ---- Parte 1: so ActiveX (nao usa command) ----
      (princ "\nPurge geral via ActiveX (3 passadas)...")
      (repeat 3 (vl-catch-all-apply 'vla-PurgeAll (list doc)))
      (princ "\nAUDIT via ActiveX...")
      (vl-catch-all-apply 'vla-AuditInfo (list doc :vlax-true))

      ;; ---- Parte 2: comandos (chamadas diretas, uma por linha) ----
      (princ "\nLimpando Regapps...")
      (command "_.-PURGE" "_R" "*" "_N")
      (al:fim-cmd)
      (princ "\nGeometria de comprimento zero...")
      (command "_.-PURGE" "_Z")
      (al:fim-cmd)
      (princ "\nTextos vazios...")
      (command "_.-PURGE" "_E")
      (al:fim-cmd)
      (princ "\nDados DGN orfaos...")
      (command "_.-PURGE" "_O")
      (al:fim-cmd)
      (princ "\nLista de escalas...")
      (command "_.-SCALELISTEDIT" "_R" "_Y" "_E")
      (al:fim-cmd)
      (princ "\nPurge final...")
      (vl-catch-all-apply 'vla-PurgeAll (list doc))
      (setq depois (cont))
      (setvar "CMDECHO" 1)
      (vla-EndUndoMark doc)
      (princ "\n==================================================")
      (princ "\nITEM               ANTES       DEPOIS")
      (mapcar '(lambda (nm a d)
                 (princ (strcat "\n" (al:pad nm 19) (al:pad (al:int a) 12) (al:int d))))
              '("Regapps" "Blocos" "Layers" "Tipos de linha" "Escalas" "Dados DGN")
              antes depois)
      (princ "\n==================================================")
      (princ "\nSalve com SAVEAS (arquivo novo) para o tamanho cair de verdade.")
      (textscr)
    )
  )
  (princ)
)

;;; ====================== HACHLEVE ======================

;; Distancia de ponto a segmento (2D)
(defun hl:dseg (p a b / dx dy l2 k)
  (setq dx (- (car b) (car a))
        dy (- (cadr b) (cadr a))
        l2 (+ (* dx dx) (* dy dy)))
  (if (< l2 1e-16)
    (distance (list (car p) (cadr p)) (list (car a) (cadr a)))
    (progn
      (setq k (/ (+ (* (- (car p) (car a)) dx) (* (- (cadr p) (cadr a)) dy)) l2)
            k (max 0.0 (min 1.0 k)))
      (distance (list (car p) (cadr p))
                (list (+ (car a) (* k dx)) (+ (cadr a) (* k dy))))
    )
  )
)

;; Simplifica poligono fechado: tira vertices a menos de TOL da reta
(defun hl:simplifica (pts tol / out anchor run cand rest)
  (setq tol (max tol 1e-6))
  (if (and (cdr pts) (equal (car pts) (last pts) 1e-8))
    (setq pts (reverse (cdr (reverse pts))))
  )
  (setq out    (list (car pts))
        anchor (car pts)
        rest   (append (cdr pts) (list (car pts)))
        run    nil)
  (while rest
    (setq cand (car rest))
    (if (or (null run)
            (and (< (length run) 60)
                 (vl-every '(lambda (q) (<= (hl:dseg q anchor cand) tol)) run)))
      (setq run  (cons cand run)
            rest (cdr rest))
      (setq anchor (car run)
            out    (cons anchor out)
            run    nil)
    )
  )
  (reverse out)
)

;; Simplifica uma LWPOLYLINE (so se nao tiver arcos)
(defun hl:simplificar-pl (e tol / ed pts nv)
  (setq ed (entget e))
  (if (and (= (cdr (assoc 0 ed)) "LWPOLYLINE")
           (vl-every '(lambda (x) (or (/= (car x) 42) (equal (cdr x) 0.0 1e-10))) ed))
    (progn
      (setq pts (mapcar 'cdr (vl-remove-if-not '(lambda (x) (= (car x) 10)) ed))
            nv  (hl:simplifica pts tol))
      (if (and (>= (length nv) 3) (< (length nv) (length pts)))
        (vl-catch-all-apply 'vlax-put
          (list (vlax-ename->vla-object e) 'Coordinates (apply 'append nv)))
      )
    )
  )
)

;; Entidades criadas depois de EL
(defun hl:novas (el / e out)
  (setq e (if el (entnext el) (entnext)))
  (while e (setq out (cons e out) e (entnext e)))
  (reverse out)
)

(defun hl:apagar (lst)
  (foreach e lst (if (and e (entget e)) (entdel e)))
)

(defun hl:area (lst / tot a)
  (setq tot 0.0)
  (foreach e lst
    (setq a (vl-catch-all-apply 'vla-get-Area (list (vlax-ename->vla-object e))))
    (if (and tot (numberp a)) (setq tot (+ tot a)) (setq tot nil))
  )
  tot
)

(defun hl:area-ok (lst a0 tol / a1)
  (setq a1 (hl:area lst))
  (and a1 a0 (> a0 0.0) (<= (abs (- a1 a0)) (* tol a0)))
)

;; Contornos (polilinhas) de uma hachura
(defun hl:contornos (h / el)
  (setq el (entlast))
  (al:cmd (list "_.HATCHGENERATEBOUNDARY" h ""))
  (vl-remove-if-not '(lambda (e) (wcmatch (cdr (assoc 0 (entget e))) "LWPOLYLINE,POLYLINE,LINE,ARC,SPLINE,CIRCLE,ELLIPSE"))
                    (hl:novas el))
)

;; Hachura SOLID a partir de objetos (enames)
(defun hl:hachurar (lst / ss el)
  (setq ss (ssadd))
  (foreach e lst (if (and e (entget e)) (ssadd e ss)))
  (if (> (sslength ss) 0)
    (progn
      (setq el (entlast))
      (al:cmd (list "_.-HATCH" "_P" "_SOLID" "_S" ss "" ""))
      (vl-remove-if-not '(lambda (e) (= (cdr (assoc 0 (entget e))) "HATCH")) (hl:novas el))
    )
  )
)

;; Copia layer / cor / transparencia
(defun hl:props (novas h / src)
  (setq src (vlax-ename->vla-object h))
  (foreach e novas
    (setq e (vlax-ename->vla-object e))
    (vl-catch-all-apply 'vla-put-Layer (list e (vla-get-Layer src)))
    (vl-catch-all-apply 'vla-put-TrueColor (list e (vla-get-TrueColor src)))
    (vl-catch-all-apply 'vla-put-EntityTransparency (list e (vla-get-EntityTransparency src)))
  )
)

;; Regioes + uniao em pares
(defun hl:regioes (pls / r out)
  (setq r (vl-catch-all-apply 'vlax-invoke (list *hl:ms* 'AddRegion pls)))
  (if (vl-catch-all-error-p r)
    (progn
      (foreach p pls
        (setq r (vl-catch-all-apply 'vlax-invoke (list *hl:ms* 'AddRegion (list p))))
        (if (and (not (vl-catch-all-error-p r)) (listp r)) (setq out (append r out)))
      )
      out
    )
    r
  )
)

(defun hl:uniao (regs / out a b n)
  (setq n 1)
  (while (and (cdr regs) (> n 0))
    (setq out nil n 0)
    (while regs
      (setq a (car regs) b (cadr regs) regs (cddr regs))
      (cond
        ((null b) (setq out (cons a out)))
        ((vl-catch-all-error-p (vl-catch-all-apply 'vla-Boolean (list a acUnion b)))
         (setq out (cons a out))
         (if (not (vlax-erased-p b)) (setq out (cons b out))))
        (T (setq out (cons a out) n (1+ n)))
      )
    )
    (setq regs (reverse out))
  )
  regs
)

;; PASSO 1: hachura com muitos contornos -> une. Retorna novas hachuras ou nil
(defun hl:passo-unir (h / a0 bnd pls regs nh)
  (setq a0  (hl:area (list h))
        bnd (hl:contornos h)
        pls (mapcar 'vlax-ename->vla-object
                    (vl-remove-if-not '(lambda (e) (= (cdr (assoc 0 (entget e))) "LWPOLYLINE")) bnd)))
  (if pls (setq regs (hl:regioes pls)))
  (hl:apagar bnd)
  (if regs
    (progn
      (setq regs (vl-remove-if 'vlax-erased-p (hl:uniao regs))
            nh   (hl:hachurar (mapcar 'vlax-vla-object->ename regs)))
      (foreach r regs (if (not (vlax-erased-p r)) (vla-Delete r)))
    )
  )
  (if (and nh (hl:area-ok nh a0 0.005))
    (progn (hl:props nh h) (entdel h) nh)
    (progn (hl:apagar nh) nil)
  )
)

;; PASSO 2: simplifica contornos. Retorna novas hachuras ou nil
(defun hl:passo-simplificar (h tol / a0 v0 bnd nh v1)
  (setq a0  (hl:area (list h))
        v0  (al:arestas h)
        bnd (hl:contornos h))
  (foreach e bnd (hl:simplificar-pl e tol))
  (setq nh (hl:hachurar bnd))
  (hl:apagar bnd)
  (if nh (setq v1 (apply '+ (mapcar 'al:arestas nh))))
  (if (and nh (hl:area-ok nh a0 0.01) (< v1 v0))
    (progn (hl:props nh h) (entdel h) nh)
    (progn (hl:apagar nh) nil)
  )
)

;; Processa uma hachura -> lista das hachuras finais
(defun hl:processar (h tol / cur r res)
  (setq cur (list h))
  (if (> (cdr (assoc 91 (entget h))) 20)
    (if (setq r (hl:passo-unir h)) (setq cur r))
  )
  (foreach x cur
    (setq r (hl:passo-simplificar x tol))
    (setq res (append res (if r r (list x))))
  )
  res
)

(defun c:HACHLEVE (/ *error* doc vars ss lst i e ed tol k n v0 v1 r totA totD ssN fal t0)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
  (defun *error* (m)
    (foreach v vars (vl-catch-all-apply 'setvar v))
    (vla-EndUndoMark doc)
    (if (not (wcmatch (strcase m) "*BREAK*,*CANCEL*,*EXIT*")) (princ (strcat "\nErro: " m)))
    (princ)
  )
  (cond
    ((null (getcname "_HATCHGENERATEBOUNDARY"))
     (princ "\nEste AutoCAD nao tem o comando HATCHGENERATEBOUNDARY (precisa 2016 ou mais novo)."))
    (T
     (if (= (getvar "TILEMODE") 0) (setvar "TILEMODE" 1))
     (setq *hl:ms* (vla-get-ModelSpace doc))
     (initget "Todas Selecionar")
     (setq ss (cond ((getkword "\nHachuras SOLID [Todas/Selecionar] <Todas>: ")) ("Todas")))
     (setq ss (if (= ss "Todas")
                (ssget "_X" '((0 . "HATCH") (2 . "SOLID") (410 . "Model")))
                (ssget '((0 . "HATCH") (2 . "SOLID")))))
     (if (null ss)
       (princ "\nNenhuma hachura SOLID encontrada.")
       (progn
         (initget 4)
         (setq tol (getdist "\nTolerancia de simplificacao em unidades do desenho (0 = so pontos alinhados) <0.01>: "))
         (if (null tol) (setq tol 0.01))

         ;; lista (sem gradientes)
         (setq i 0)
         (repeat (sslength ss)
           (setq e (ssname ss i) i (1+ i) ed (entget e))
           (if (/= (cdr (assoc 450 ed)) 1) (setq lst (cons e lst)))
         )
         (setq lst (reverse lst))

         (vla-StartUndoMark doc)
         (setq vars (mapcar '(lambda (v) (list v (getvar v)))
                            '("CMDECHO" "HPSEPARATE" "HPASSOC" "OSMODE" "HPISLANDDETECTION")))
         (foreach v '(("CMDECHO" 0) ("HPSEPARATE" 0) ("HPASSOC" 0) ("OSMODE" 0) ("HPISLANDDETECTION" 0))
           (vl-catch-all-apply 'setvar v))
         (if (= (getvar "WORLDUCS") 0) (command "_.UCS" "_W"))

         (setq k 0 n (length lst) totA 0 totD 0 fal 0 ssN (ssadd) t0 (getvar "MILLISECS"))
         (foreach h lst
           (setq k (1+ k) v0 (al:arestas h))
           (princ (strcat "\n[" (itoa k) "/" (itoa n) "] " (cdr (assoc 8 (entget h)))
                          ": " (al:int v0) " arestas -> "))
           ;; chamada direta: tem comandos dentro (nao pode ir em vl-catch-all-apply)
           (setq r (hl:processar h tol))
           (if (vl-catch-all-error-p r)
             (progn
               (setq fal (1+ fal) totA (+ totA v0) totD (+ totD v0))
               (princ (strcat "ERRO: " (vl-catch-all-error-message r) " (mantida)")))
             (progn
               (setq v1 (apply '+ (mapcar 'al:arestas r)))
               (setq totA (+ totA v0) totD (+ totD v1))
               (foreach x r (ssadd x ssN))
               (princ (strcat (al:int v1)
                              (if (< v1 v0)
                                (strcat "  (-" (rtos (* 100.0 (/ (- v0 v1) (float (max v0 1)))) 2 0) "%)")
                                "  (sem ganho, mantida)")))
             )
           )
         )
         (if (> (sslength ssN) 0) (al:cmd (list "_.DRAWORDER" ssN "" "_B")))
         (foreach v vars (vl-catch-all-apply 'setvar v))
         (vla-EndUndoMark doc)
         (princ "\n==================================================")
         (princ (strcat "\nHachuras processadas: " (itoa n) "   com erro: " (itoa fal)))
         (princ (strcat "\nArestas antes : " (al:int totA)))
         (princ (strcat "\nArestas depois: " (al:int totD)
                        (if (> totA 0)
                          (strcat "  (-" (rtos (* 100.0 (/ (- totA totD) (float totA))) 2 0) "%)")
                          "")))
         (princ (strcat "\nTempo: " (rtos (/ (- (getvar "MILLISECS") t0) 1000.0) 2 1) " s"))
         (princ "\nPara desfazer tudo: U")
         (princ "\n==================================================")
         (textscr)
       )
     )
    )
  )
  (princ)
)

(princ "\ndwg_cleanup_optimize (v3) carregado. Comandos: DIAGPESO | LIMPADWG | HACHLEVE")
(princ)
