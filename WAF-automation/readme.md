# WAF Automation
the main idea for this proyect is to make a script to automate the renewal of SSL script, ideally to work together with CertBot in order to dont care about the renewal of SSL certificates:

the workflow of this process should be:

- renewal of SSL certificate using certbot option
- sending of the SSL certificate to OBS that is avaible only internally in huawei.
- after sending use the huawei API's, Terraform, SDK, or any medium to renew the certificate inside the WAF.

extras:
- excecute the process on specific time before SSL expiration.
- adapt to fg to make it serverless or smth.

---
the idea is that the infra is already provided by the other terraform setup, it contains:
DNS : entry of the website that redirects to the WAF
WAF : a firewall that uploads a SSL certificate and redirects to the ELB
ELB : redirects to a vpn 
VPN : sends traffic to another vpn

as a simulation:
VPN : recieves traffic and resends to a ECS with certbot and a apache deployed
ECS : generates the certificate and regenerates it.
