# =====================================================================
# Volta os timers do OSPF ao padrão (hello 10s / dead 40s)
# ---------------------------------------------------------------------
# Use para repetir a comparação "antes x depois" (Teste 1B x Teste 2).
# Rode nos 3 roteadores, nas duas pontas de cada link, uma logo após a outra.
# =====================================================================
/routing ospf interface-template set [find comment="MPLS principal"] hello-interval=10s dead-interval=40s
/routing ospf interface-template set [find comment="LAN matriz"] hello-interval=10s dead-interval=40s
:put "Timers no padrao. Confira: /routing ospf neighbor print"
