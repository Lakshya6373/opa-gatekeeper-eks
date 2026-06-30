output "gatekeeper_status" {
  value = "kubectl get pods -n gatekeeper-system"
}
output "constraints_command" {
  value = "kubectl get constraints"
}
