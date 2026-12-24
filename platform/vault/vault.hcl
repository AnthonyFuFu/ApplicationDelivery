# 單一節點，資料存在 /vault/data（local-path）
ui            = true
disable_mlock = true
api_addr      = "https://192.168.0.188:30820"
cluster_addr  = "https://vault-0.vault-internal:8201"

storage "raft" {
  path    = "/vault/data"
  node_id = "vault-0"
}

listener "tcp" {
  address         = "0.0.0.0:8200"
  cluster_address = "0.0.0.0:8201"
  tls_cert_file   = "/vault/tls/tls.crt"
  tls_key_file    = "/vault/tls/tls.key"
}
