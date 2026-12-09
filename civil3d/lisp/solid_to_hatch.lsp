;;; ==========================================================================
;;;  solid_to_hatch.lsp
;;;  Converte os SOLIDs (2D Solid) gerados pelo "Export Civil 3D Drawing"
;;;  (analise de elevacao das superficies) em HACHURAS SOLID, agrupadas por
;;;  layer + cor. Cada cor da analise vira uma hachura (ou poucas), em vez de
;;;  milhares de triangulos.
;;;
;;;  Comando: SOL2HACH
;;;
;;;  Modos:
;;;    Unir   -> junta os triangulos de cada cor (regioes + uniao) e cria uma
;;;              hachura limpa. Mais leve no final. Se der problema em alguma
;;;              cor, cai automaticamente no modo Rapido para aquela cor.
;;;    Rapido -> cada triangulo vira um contorno dentro de hachuras de ate
;;;              1000 contornos. Mais rapido de processar, arquivo um pouco
;;;              mais pesado que o modo Unir (mas muito mais leve que os SOLIDs).
;;;
;;;  Tudo fica num unico UNDO: se nao gostar, digite U.
;;; ==========================================================================
(vl-load-com)

(setq *s2h:maxloops* 1000)   ; contornos por hachura no modo Rapido
(setq *s2h:tol* 0.005)       ; tolerancia na conferencia de area (0,5%)

;;; ---------------- Utilitarios ----------------

;; Pontos do SOLID em WCS (2D, Z=0). Ordem do SOLID: 10,11,13,12
(defun s2h:pts (ent / ed p l)
  (setq ed (entget ent))
  (foreach c '(10 11 13 12)
    (if (assoc c ed)
      (progn
        (setq p (trans (cdr (assoc c ed)) ent 0)
              p (list (car p) (cadr p))
        )
        (if (not (and l (equal p (car l) 1e-8)))
          (setq l (cons p l))
        )
      )
    )
  )
  (if (and (cdr l) (equal (car l) (last l) 1e-8))
    (setq l (cdr l))
  )
  (reverse l)
)

;; Area de poligono (formula de Gauss)
(defun s2h:area (l / a)
  (setq a 0.0)
  (mapcar '(lambda (p q)
             (setq a (+ a (- (* (car p) (cadr q)) (* (car q) (cadr p)))))
           )
          l
          (append (cdr l) (list (car l)))
  )
  (abs (* 0.5 a))
)

;; Cria polilinha fechada (temporaria) no Model Space
(defun s2h:pline (pts / o)
  (setq o (vl-catch-all-apply 'vlax-invoke
            (list *s2h:ms* 'AddLightWeightPolyline (apply 'append pts))))
  (if (vl-catch-all-error-p o)
    nil
    (progn (vla-put-Closed o :vlax-true) o)
  )
)

;; Array de objetos para AppendOuterLoop
(defun s2h:objarr (lst)
  (vlax-make-variant
    (vlax-safearray-fill
      (vlax-make-safearray vlax-vbObject (cons 0 (1- (length lst))))
      lst
    )
  )
)

;; Apaga objeto VLA com seguranca
(defun s2h:del (o)
  (if (and o (not (vlax-erased-p o)))
    (vl-catch-all-apply 'vla-Delete (list o))
  )
)

;;; ---------------- Regioes e uniao ----------------

(defun s2h:regioes (pls / r out)
  (setq r (vl-catch-all-apply 'vlax-invoke (list *s2h:ms* 'AddRegion pls)))
  (if (vl-catch-all-error-p r)
    ;; algum contorno ruim: tenta um por um
    (progn
      (foreach p pls
        (setq r (vl-catch-all-apply 'vlax-invoke (list *s2h:ms* 'AddRegion (list p))))
        (if (and (not (vl-catch-all-error-p r)) (listp r))
          (setq out (append r out))
        )
      )
      out
    )
    r
  )
)

;; Uniao em pares (arvore) - bem mais rapida que unir um a um
(defun s2h:uniao (regs / out a b n)
  (setq n 1)
  (while (and (cdr regs) (> n 0))
    (setq out nil
          n   0
    )
    (while regs
      (setq a    (car regs)
            b    (cadr regs)
            regs (cddr regs)
      )
      (cond
        ((null b) (setq out (cons a out)))
        ((vl-catch-all-error-p (vl-catch-all-apply 'vla-Boolean (list a acUnion b)))
         (setq out (cons a out))
         (if (not (vlax-erased-p b)) (setq out (cons b out)))
        )
        (T (setq out (cons a out) n (1+ n)))
      )
    )
    (setq regs (reverse out))
  )
  regs
)

;;; ---------------- Hachuras ----------------

;; Lista de hachuras criadas depois da entidade EL
(defun s2h:novas-hachuras (el / e out)
  (setq e (if el (entnext el) (entnext)))
  (while e
    (if (= (cdr (assoc 0 (entget e))) "HATCH")
      (setq out (cons (vlax-ename->vla-object e) out))
    )
    (setq e (entnext e))
  )
  out
)

;; Hachura a partir das regioes unidas (comando -HATCH, trata furos/ilhas)
(defun s2h:hachura-regioes (regs / ss el)
  (setq ss (ssadd))
  (foreach r regs
    (if (not (vlax-erased-p r))
      (ssadd (vlax-vla-object->ename r) ss)
    )
  )
  (setq el (entlast))
  (s2h:cmd (list "_.-HATCH" "_P" "_SOLID" "_S" ss "" ""))
  (s2h:novas-hachuras el)
)

;; Executa um comando token a token (sem apply / vl-catch-all-apply,
;; que dao "bad order function: COMMAND" no AutoCAD 2015+)
(defun s2h:cmd (lst)
  (foreach x lst (command x))
  (repeat 5 (if (> (getvar "CMDACTIVE") 0) (command)))
)

;; Hachura com cada triangulo como contorno (modo Rapido / plano B)
(defun s2h:hachura-loops (pls / out h n)
  (while pls
    (setq h (vla-AddHatch *s2h:ms* acHatchPatternTypePreDefined "SOLID" :vlax-false)
          n 0
    )
    (while (and pls (< n *s2h:maxloops*))
      (vl-catch-all-apply 'vla-AppendOuterLoop (list h (s2h:objarr (list (car pls)))))
      (setq pls (cdr pls)
            n   (1+ n)
      )
    )
    (vl-catch-all-apply 'vla-Evaluate (list h))
    (setq out (cons h out))
  )
  out
)

;; Soma das areas das hachuras (nil se nao der para ler)
(defun s2h:area-hachuras (hs / tot a)
  (setq tot 0.0)
  (foreach h hs
    (setq a (vl-catch-all-apply 'vla-get-Area (list h)))
    (if (and tot (numberp a))
      (setq tot (+ tot a))
      (setq tot nil)
    )
  )
  tot
)

;;; ---------------- Processa um grupo (mesma layer + cor) ----------------
;;; Retorna (lista-de-hachuras modo-usado n-triangulos)
(defun s2h:grupo (ents modo / src pts pls atri regs hs ah usado o)
  (setq src  (vlax-ename->vla-object (car ents))
        atri 0.0
  )
  ;; contornos temporarios
  (foreach e ents
    (setq pts (s2h:pts e))
    (if (and (>= (length pts) 3) (> (s2h:area pts) 1e-10) (setq o (s2h:pline pts)))
      (setq pls  (cons o pls)
            atri (+ atri (s2h:area pts))
      )
    )
  )
  (if pls
    (progn
      (setq pls (reverse pls))
      ;; modo Unir
      (if (= modo "Unir")
        (progn
          (setq regs (s2h:regioes pls))
          (if regs
            (progn
              (setq regs (s2h:uniao regs)
                    hs   (s2h:hachura-regioes regs)
                    ah   (s2h:area-hachuras hs)
              )
              (foreach r regs (s2h:del r))
              ;; confere a area; se nao bater, descarta e usa o modo Rapido
              (if (and hs ah (> atri 0.0)
                       (<= (abs (- ah atri)) (* *s2h:tol* atri)))
                (setq usado "Unir")
                (progn (foreach h hs (s2h:del h)) (setq hs nil))
              )
            )
          )
        )
      )
      ;; modo Rapido (ou plano B)
      (if (null hs)
        (setq hs    (s2h:hachura-loops pls)
              usado (if (= modo "Unir") "Rapido (plano B)" "Rapido")
        )
      )
      (foreach p pls (s2h:del p))
      ;; copia layer e cor do SOLID original
      (foreach h hs
        (vl-catch-all-apply 'vla-put-Layer (list h (vla-get-Layer src)))
        (vl-catch-all-apply 'vla-put-TrueColor (list h (vla-get-TrueColor src)))
      )
    )
  )
  (list hs usado (length ents))
)

;;; ---------------- Comando ----------------
(defun c:SOL2HACH (/ *error* doc vars modo apagar flt ss i e ed lst grupos atual
                     ents k n r hs ssH nSol nHat nFal t0 chave)

  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))

  (defun *error* (m)
    (foreach v vars (vl-catch-all-apply 'setvar v))
    (vla-EndUndoMark doc)
    (if (not (wcmatch (strcase m) "*BREAK*,*CANCEL*,*EXIT*"))
      (princ (strcat "\nErro: " m))
    )
    (princ)
  )

  ;; precisa estar no Model e em UCS Universal
  (if (= (getvar "TILEMODE") 0) (setvar "TILEMODE" 1))
  (setq *s2h:ms* (vla-get-ModelSpace doc))

  ;; ---- Opcoes ----
  (initget "Todos Selecionar")
  (setq ss (cond ((getkword "\nSolidos [Todos/Selecionar] <Todos>: ")) ("Todos")))
  (setq flt '((0 . "SOLID") (410 . "Model")))
  (setq ss (if (= ss "Todos") (ssget "_X" flt) (ssget flt)))

  (if (null ss)
    (princ "\nNenhum SOLID encontrado no Model.")
    (progn
      (initget "Unir Rapido")
      (setq modo (cond ((getkword "\nModo [Unir/Rapido] <Unir>: ")) ("Unir")))
      (initget "Sim Nao")
      (setq apagar (cond ((getkword "\nApagar os SOLIDs originais depois? [Sim/Nao] <Sim>: "))
                         ("Sim")))

      (vla-StartUndoMark doc)
      (setq vars (mapcar '(lambda (v) (list v (getvar v)))
                         '("CMDECHO" "HPSEPARATE" "HPASSOC" "OSMODE")))
      (foreach v '(("CMDECHO" 0) ("HPSEPARATE" 0) ("HPASSOC" 0) ("OSMODE" 0))
        (vl-catch-all-apply 'setvar v)
      )
      (if (= (getvar "WORLDUCS") 0) (command "_.UCS" "_W"))
      (setq t0 (getvar "MILLISECS"))

      ;; ---- Agrupa por layer + cor ----
      (setq i 0)
      (repeat (sslength ss)
        (setq e  (ssname ss i)
              i  (1+ i)
              ed (entget e)
              lst (cons (cons (strcat (cdr (assoc 8 ed))
                                      "|" (vl-princ-to-string (cdr (assoc 62 ed)))
                                      "|" (vl-princ-to-string (cdr (assoc 420 ed)))
                                      "|" (vl-princ-to-string (cdr (assoc 430 ed))))
                              e)
                        lst)
        )
      )
      (setq lst (vl-sort lst '(lambda (a b) (< (car a) (car b)))))
      (foreach x lst
        (if (and atual (/= (car x) atual))
          (setq grupos (cons (cons atual ents) grupos)
                ents   nil)
        )
        (setq atual (car x)
              ents  (cons (cdr x) ents))
      )
      (if ents (setq grupos (cons (cons atual ents) grupos)))
      (setq grupos (reverse grupos))

      (princ (strcat "\n" (itoa (sslength ss)) " SOLIDs em "
                     (itoa (length grupos)) " grupo(s) de layer/cor."))

      ;; ---- Processa ----
      (setq k 0 n (length grupos) nSol 0 nHat 0 nFal 0 ssH (ssadd))
      (foreach g grupos
        (setq k     (1+ k)
              chave (car g)
              ents  (cdr g))
        (princ (strcat "\n[" (itoa k) "/" (itoa n) "] " chave
                       " - " (itoa (length ents)) " triangulos... "))
        ;; chamada direta: o -HATCH la dentro nao pode rodar sob vl-catch-all-apply
        (setq r (s2h:grupo ents modo))
        (cond
          ((or (vl-catch-all-error-p r) (null (car r)))
           (setq nFal (1+ nFal))
           (princ (strcat "FALHOU"
                          (if (vl-catch-all-error-p r)
                            (strcat ": " (vl-catch-all-error-message r))
                            "")
                          " (SOLIDs mantidos)"))
          )
          (T
           (setq hs   (car r)
                 nHat (+ nHat (length hs))
                 nSol (+ nSol (length ents)))
           (foreach h hs (ssadd (vlax-vla-object->ename h) ssH))
           (princ (strcat "OK -> " (itoa (length hs)) " hachura(s) [" (cadr r) "]"))
           (if (= apagar "Sim")
             (foreach e ents (entdel e))
           )
          )
        )
      )

      ;; hachuras para tras (linhas, textos e curvas ficam por cima)
      (if (> (sslength ssH) 0)
        (s2h:cmd (list "_.DRAWORDER" ssH "" "_B"))
      )

      (foreach v vars (vl-catch-all-apply 'setvar v))
      (vla-EndUndoMark doc)

      (princ "\n==================================================")
      (princ (strcat "\nSOLIDs convertidos : " (itoa nSol)))
      (princ (strcat "\nHachuras criadas   : " (itoa nHat)))
      (princ (strcat "\nGrupos com falha   : " (itoa nFal)))
      (princ (strcat "\nTempo              : "
                     (rtos (/ (- (getvar "MILLISECS") t0) 1000.0) 2 1) " s"))
      (princ "\nDica: rode PURGE e AUDIT e salve o arquivo. Para desfazer tudo: U")
      (princ "\n==================================================")
    )
  )
  (princ)
)

(princ "\nsolid_to_hatch carregado. Comando: SOL2HACH")
(princ)
