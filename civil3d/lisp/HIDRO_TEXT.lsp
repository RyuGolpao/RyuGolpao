;;; ------------------------------------------------------------------
;;; HIDRO.lsp  -  Area Hidro (Civil 3D)
;;; Comando: HIDRO
;;; Fluxo:
;;;   1) Seleciona a superficie
;;;   2) Define o tamanho do texto
;;;   3) Seleciona o local do texto
;;;   4) Aponta a direcao do texto (rotacao tipo TOrient: o texto
;;;      nunca fica de cabeca pra baixo)
;;; Cria um MText na layer _Text: "Area Hidro = XXXX,XX m2"
;;; usando a 3D Surface Area (valor completo, com 2 decimais)
;;; ------------------------------------------------------------------

(vl-load-com)

(defun c:HIDRO ( / sel ent ed obj area oldz sarea txt h pt ang v)

  ;; 1) Selecionar a superficie
  (setq sel (entsel "\nSelecione a superficie: "))

  (cond
    ((null sel)
     (princ "\nNenhum objeto selecionado."))

    (t
     (setq ent (car sel)
           ed  (entget ent))

     (if (not (wcmatch (strcase (cdr (assoc 0 ed))) "AECC_*SURFACE"))
       (princ "\nO objeto selecionado nao e uma superficie do Civil 3D.")

       (progn
         ;; Le a 3D Surface Area via COM
         (setq obj (vlax-ename->vla-object ent))
         (setq area
           (vl-catch-all-apply
             '(lambda ()
                (vlax-get-property
                  (vlax-get-property obj 'Statistics)
                  'Area3d))))

         (if (or (vl-catch-all-error-p area) (not (numberp area)))
           (princ "\nNao foi possivel ler a 3D Surface Area da superficie.")

           (progn
             ;; Valor completo com 2 decimais e virgula (ex.: 2011,20)
             (setq oldz (getvar "DIMZIN"))
             (setvar "DIMZIN" 0)
             (setq sarea (rtos area 2 2))
             (setvar "DIMZIN" oldz)
             (setq sarea (vl-string-subst "," "." sarea))

             ;; \U+00C1 = A com acento / \U+00B2 = m com expoente 2
             (setq txt (strcat "\\U+00C1rea Hidro = " sarea " m\\U+00B2"))

             ;; 2) Tamanho do texto
             (or *hs-h* (setq *hs-h* 2.5))
             (initget 6) ; nao aceita zero nem negativo
             (setq h (getdist (strcat "\nTamanho do texto <"
                                      (rtos *hs-h* 2 2) ">: ")))
             (if h (setq *hs-h* h) (setq h *hs-h*))

             ;; 3) Local do texto
             (setq pt (getpoint "\nSelecione o local do texto: "))

             (if (null pt)
               (princ "\nComando cancelado.")

               (progn
                 ;; 4) Rotacao tipo TOrient
                 ;; O usuario aponta a direcao a partir do ponto de insercao
                 (setq ang (getangle pt "\nAponte a direcao do texto (Enter = 0): "))
                 (if (null ang) (setq ang 0.0))

                 ;; Mantem o texto sempre legivel (nunca de cabeca pra baixo):
                 ;; se o angulo estiver entre 90 e 270 graus, inverte 180
                 (if (and (> ang (/ pi 2)) (<= ang (* 1.5 pi)))
                   (setq ang (+ ang pi)))

                 ;; Normaliza entre 0 e 2PI
                 (setq ang (rem ang (* 2.0 pi)))
                 (if (< ang 0) (setq ang (+ ang (* 2.0 pi))))

                 ;; Converte o angulo do UCS atual para o WCS (group 50)
                 (setq v   (trans (list (cos ang) (sin ang) 0.0) 1 0 T)
                       ang (angle '(0.0 0.0 0.0) v))

                 ;; Cria a layer _Text se nao existir
                 (if (not (tblsearch "LAYER" "_Text"))
                   (entmake
                     (list
                       '(0 . "LAYER")
                       '(100 . "AcDbSymbolTableRecord")
                       '(100 . "AcDbLayerTableRecord")
                       '(2 . "_Text")
                       '(70 . 0)
                       '(62 . 7)
                       '(6 . "Continuous"))))

                 ;; Cria o MText na layer _Text (insercao: superior esquerdo)
                 (entmake
                   (list
                     '(0 . "MTEXT")
                     '(100 . "AcDbEntity")
                     '(8 . "_Text")
                     '(100 . "AcDbMText")
                     (cons 10 (trans pt 1 0))
                     (cons 40 h)
                     '(41 . 0.0)
                     '(71 . 1)
                     '(72 . 1)
                     (cons 1 txt)
                     (cons 7 (getvar "TEXTSTYLE"))
                     (cons 50 ang)))

                 (princ "\nMText criado na layer _Text.")
               )
             )
           )
         )
       )
     )
    )
  )
  (princ)
)

(princ "\nLISP carregado. Digite HIDRO para iniciar.")
(princ)
