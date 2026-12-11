###############################################################################
# METRICS SERVER
# Required for the HorizontalPodAutoscaler and `kubectl top`. Values come from values/metrics-server.yaml.
###############################################################################
resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  namespace  = "kube-system"
  version    = "3.14.0"

  values = [file("${path.module}/values/metrics-server.yaml")]

  set = [
    {
      name  = "tolerations[0].key"
      value = "CriticalAddonsOnly"
    },
    {
      name  = "tolerations[0].operator"
      value = "Exists"
    },
    {
      name  = "tolerations[0].effect"
      value = "NoSchedule"
    }
  ]

  depends_on = [module.eks]

  atomic          = true
  cleanup_on_fail = true
}
