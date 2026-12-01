package main

# Deny rules are evaluated against each Kubernetes object passed to conftest.

deny[msg] {
  input.kind == "Deployment"
  not input.spec.template.spec.securityContext.runAsNonRoot == true
  msg := "Deployment must set pod securityContext.runAsNonRoot=true"
}

deny[msg] {
  input.kind == "Deployment"
  not input.spec.template.spec.automountServiceAccountToken == false
  msg := "Deployment must set automountServiceAccountToken=false"
}

deny[msg] {
  input.kind == "Deployment"
  not input.spec.template.spec.securityContext.seccompProfile.type == "RuntimeDefault"
  msg := "Deployment must use the RuntimeDefault seccomp profile"
}

deny[msg] {
  input.kind == "Deployment"
  input.spec.template.spec.hostNetwork == true
  msg := "hostNetwork is not allowed"
}

deny[msg] {
  input.kind == "Deployment"
  input.spec.template.spec.hostPID == true
  msg := "hostPID is not allowed"
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.securityContext.allowPrivilegeEscalation == false
  msg := sprintf("container %s must set allowPrivilegeEscalation=false", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.securityContext.readOnlyRootFilesystem == true
  msg := sprintf("container %s must set readOnlyRootFilesystem=true", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not drop_all(container)
  msg := sprintf("container %s must drop ALL capabilities", [container.name])
}

drop_all(container) {
  container.securityContext.capabilities.drop[_] == "ALL"
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.cpu
  msg := sprintf("container %s must set resources.requests.cpu", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.memory
  msg := sprintf("container %s must set resources.requests.memory", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.cpu
  msg := sprintf("container %s must set resources.limits.cpu", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.memory
  msg := sprintf("container %s must set resources.limits.memory", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.livenessProbe
  msg := sprintf("container %s must define a liveness probe", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.readinessProbe
  msg := sprintf("container %s must define a readiness probe", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  endswith(container.image, ":latest")
  msg := sprintf("container %s must not use the mutable latest tag", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not contains(container.image, "@")
  not regex.match(":[A-Za-z0-9_][A-Za-z0-9_.-]*$", container.image)
  msg := sprintf("container %s must use an explicit tag or digest", [container.name])
}

deny[msg] {
  input.kind == "Deployment"
  not input.spec.replicas >= 2
  msg := "Deployment must run at least 2 replicas"
}
