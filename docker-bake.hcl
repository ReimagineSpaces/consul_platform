target "base" {
  tags = ["consul-platform-base:latest"]
  dockerfile = "Dockerfile"
}

target "deployment" {
  tags = ["consul-platform:latest"]
  dockerfile = "Dockerfile.deployment"
  contexts = {
    config-context = "."
    consul-base = "target:base"
  }
}
