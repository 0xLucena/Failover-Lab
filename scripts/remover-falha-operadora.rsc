# =====================================================================
# Remove a falha silenciosa simulada  (rodar no R1)
# =====================================================================
/ip firewall raw remove [find comment="FALHA-OPERADORA"]
/ip firewall filter remove [find comment="FALHA-OPERADORA"]
:put "Falha removida. Espere o vizinho OSPF voltar a Full no R3."
