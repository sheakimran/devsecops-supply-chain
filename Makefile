.PHONY: install test audit policy build validate verify

install:
	cd app && npm ci

test:
	cd app && npm test

audit:
	cd app && npm audit --omit=dev --audit-level=high

policy:
	conftest test kubernetes/deployment.yaml --policy policy/conftest
	kyverno apply policy/kyverno/validate --resource kubernetes/deployment.yaml

build:
	docker build -t devsecops-supply-chain:local ./app

validate:
	./scripts/validate.sh

verify:
	./scripts/verify-image.sh $(IMAGE) $(DIGEST)
