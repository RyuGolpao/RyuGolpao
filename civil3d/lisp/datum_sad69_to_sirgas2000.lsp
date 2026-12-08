;;; ==========================================================================
;;; datum_sad69_to_sirgas2000.lsp
;;; Translada todo o desenho (Model Space) de SAD69 para SIRGAS 2000
;;; (mesma zona UTM) aplicando o deslocamento dE, dN calculado no ProGriD
;;; do IBGE. Tambem corrige as viewports dos layouts para continuarem
;;; mostrando a mesma area.
;;;
;;; Uso (no AutoCAD / Civil 3D ou via script/accoreconsole):
;;;   (load "C:/CAD/lisp/datum_sad69_to_sirgas2000.lsp")
;;;   (sad2sirgas dE dN)                       ; so translacao
;;;   (sad2sirgas-rot dE dN ang baseX baseY)   ; gira 'ang' graus (anti-horario)
;;;                                            ; em torno de baseX,baseY e
;;;                                            ; depois translada dE,dN
;;;   Comando interativo: SAD2SIRGAS
;;;
;;; Em lote: use batch/batch_sad69_to_sirgas2000.bat
;;;
;;; FACA BACKUP DOS DWG ANTES DE RODAR.
;;; ==========================================================================

(setq *SAD2SIRGAS-PULA-XREF* T) ; T = nao move XREFs (cada arquivo referenciado e convertido por si)

(defun sad2sirgas (dx dy) (sad2sirgas-rot dx dy 0.0 0.0 0.0))

(defun sad2sirgas-rot (dx dy ang bx by / old-aunits old-angdir ca sa tx ty old-osmode old-cmdecho camadas lay ent ed ss i e bl n-xref vps vp tgt)
  (setq old-osmode  (getvar "OSMODE")
        old-cmdecho (getvar "CMDECHO"))
  (setq old-aunits (getvar "AUNITS") old-angdir (getvar "ANGDIR"))
  (setvar "OSMODE" 0)
  (setvar "CMDECHO" 0)
  (setvar "AUNITS" 0)   ; graus decimais
  (setvar "ANGDIR" 0)   ; anti-horario
  (command "_.UCS" "_W")

  ;; 1) Destrava e descongela todas as camadas, guardando o estado original
  (setq camadas nil
        lay (tblnext "LAYER" T))
  (while lay
    (setq ent (tblobjname "LAYER" (cdr (assoc 2 lay)))
          ed  (entget ent))
    (setq camadas (cons (cons ent (cdr (assoc 70 ed))) camadas))
    ;; bit 1 = congelada, bit 4 = travada
    (entmod (subst (cons 70 (logand (cdr (assoc 70 ed)) (~ 5))) (assoc 70 ed) ed))
    (setq lay (tblnext "LAYER")))

  ;; 2) Seleciona tudo no Model Space
  (setq ss (ssget "_X" '((410 . "Model")))
        n-xref 0)

  ;; 3) Remove XREFs da selecao (evita deslocamento em dobro)
  (if (and ss *SAD2SIRGAS-PULA-XREF*)
    (progn
      (setq i (1- (sslength ss)))
      (while (>= i 0)
        (setq e (ssname ss i))
        (if (and (= (cdr (assoc 0 (entget e))) "INSERT")
                 (setq bl (tblsearch "BLOCK" (cdr (assoc 2 (entget e)))))
                 (= 4 (logand 4 (cdr (assoc 70 bl)))))
          (progn (ssdel e ss) (setq n-xref (1+ n-xref))))
        (setq i (1- i)))))

  ;; 4) Gira (se ang <> 0) e move
  (if (and ss (> (sslength ss) 0))
    (progn
      (if (/= ang 0.0)
        (progn
          (command "_.ROTATE" ss "" (list bx by 0.0) ang)
          (princ (strcat "\nGirado " (rtos ang 2 8) " graus em torno de "
                         (rtos bx 2 4) "," (rtos by 2 4)))))
      (command "_.MOVE" ss "" '(0.0 0.0 0.0) (list dx dy 0.0))
      (princ (strcat "\n" (itoa (sslength ss)) " objetos movidos em dE=" (rtos dx 2 3)
                     " dN=" (rtos dy 2 3))))
    (princ "\nNenhum objeto no Model Space."))
  (if (> n-xref 0)
    (princ (strcat "\n" (itoa n-xref) " XREF(s) NAO movidas - converta os arquivos referenciados tambem.")))

  ;; 5) Ajusta o alvo das viewports dos layouts (ID 1 = viewport do proprio papel, ignora)
  (if (setq vps (ssget "_X" '((0 . "VIEWPORT"))))
    (progn
      (setq i 0)
      (while (< i (sslength vps))
        (setq vp (entget (ssname vps i)))
        (if (and (/= (cdr (assoc 69 vp)) 1)
                 (/= (cdr (assoc 410 vp)) "Model")
                 (setq tgt (cdr (assoc 17 vp))))
          (progn
            (setq ca (cos (* pi (/ ang 180.0)))
                  sa (sin (* pi (/ ang 180.0)))
                  tx (+ bx (- (* ca (- (car tgt) bx)) (* sa (- (cadr tgt) by))) dx)
                  ty (+ by (+ (* sa (- (car tgt) bx)) (* ca (- (cadr tgt) by))) dy))
            (entmod (subst (cons 17 (list tx ty (caddr tgt))) (assoc 17 vp) vp))))
        (setq i (1+ i)))))

  ;; 6) Restaura o estado das camadas
  (foreach c camadas
    (setq ed (entget (car c)))
    (entmod (subst (cons 70 (cdr c)) (assoc 70 ed) ed)))

  (setvar "OSMODE" old-osmode)
  (setvar "CMDECHO" old-cmdecho)
  (setvar "AUNITS" old-aunits)
  (setvar "ANGDIR" old-angdir)
  (command "_.ZOOM" "_E")
  (princ)
)

;;; Comando interativo: SAD2SIRGAS
(defun c:SAD2SIRGAS ( / dx dy ang bx by)
  (setq dx (getreal "\nDeslocamento dE (m, SIRGAS - SAD69): ")
        dy (getreal "\nDeslocamento dN (m, SIRGAS - SAD69): ")
        ang (getreal "\nRotacao em graus <0>: "))
  (if (null ang) (setq ang 0.0))
  (if (/= ang 0.0)
    (setq bx (getreal "\nBase da rotacao X: ")
          by (getreal "\nBase da rotacao Y: "))
    (setq bx 0.0 by 0.0))
  (if (and dx dy bx by) (sad2sirgas-rot dx dy ang bx by))
  (princ)
)

(princ "\ndatum_sad69_to_sirgas2000 carregado. Digite SAD2SIRGAS ou use (sad2sirgas dE dN).")
(princ)
