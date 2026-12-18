export ZABBIX_URL=http://localhost:8080
export ZABBIX_USER=terraform
export ZABBIX_PASS=innovasjonsdager

terraform init
terraform apply                         # oppretter hostgrupper, template, item, hosts, trigger
terraform plan                          # skal vise "No changes" (idempotent)
terraform apply -var load_threshold=8   # kun macro og trigger skal endres
terraform destroy   