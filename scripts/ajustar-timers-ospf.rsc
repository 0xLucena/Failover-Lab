# =====================================================================
# Ajusta os timers do OSPF para detecção rápida (hello 1s / dead 4s)
# ---------------------------------------------------------------------
# Rode nos 3 roteadores (R1, R2 e R3). Em cada um, só as linhas cujo
# comentário existe naquele roteador têm efeito; as outras não fazem nada.
#   - "MPLS principal" existe no R1 e no R3  -> link MPLS
#   - "LAN matriz"     existe no R1 e no R2  -> vizinhança R1<->R2
#
# IMPORTANTE: hello/dead precisam ser IGUAIS nas duas pontas do link.
# Enquanto só um lado mudou, a vizinhança cai. Aplique nas duas pontas
# em seguida e espere os vizinhos voltarem a Full.
# =====================================================================
/routing ospf interface-template set [find comment="MPLS principal"] hello-interval=1s dead-interval=4s
/routing ospf interface-template set [find comment="LAN matriz"] hello-interval=1s dead-interval=4s
:put "Timers ajustados. Confira: /routing ospf neighbor print"
