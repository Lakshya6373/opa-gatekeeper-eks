resource "helm_release" "gatekeeper" {
  name       = "gatekeeper"
  repository = "https://open-policy-agent.github.io/gatekeeper/charts"
  chart      = "gatekeeper"
  version    = "3.16.3"
  namespace  = var.namespace
  create_namespace = true

  values = [file("${path.module}/values/gatekeeper.yaml")]
  timeout = 300
}
