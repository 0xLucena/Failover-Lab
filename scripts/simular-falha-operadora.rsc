# =====================================================================
# Simula a "falha silenciosa" da operadora no link MPLS  (rodar no R1)
# ---------------------------------------------------------------------
# A ether2 continua com link UP, mas nenhum pacote passa por ela:
#   raw prerouting  -> descarta tudo que CHEGA pela ether2 (inclui hellos do R3)
#   raw output      -> descarta tudo que o R1 GERA para a ether2 (inclui hellos do R1)
#   filter forward  -> descarta o tráfego de passagem que SAIRIA pela ether2
# Nenhum dos dois roteadores vê a interface cair: só o dead interval do
# OSPF percebe o problema. Para desfazer: remover-falha-operadora.rsc
# =====================================================================
/ip firewall raw add chain=prerouting in-interface=ether2 action=drop comment="FALHA-OPERADORA"
/ip firewall raw add chain=output out-interface=ether2 action=drop comment="FALHA-OPERADORA"
/ip firewall filter add chain=forward out-interface=ether2 action=drop comment="FALHA-OPERADORA"
:put "Falha silenciosa ATIVA no MPLS (ether2 continua up)."
