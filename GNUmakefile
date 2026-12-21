default: testacc

DOCKER ?= docker
GO_IMAGE ?= golang:1.27.5
TERRAFORM_IMAGE ?= hashicorp/terraform:1.9
DOCKER_USER ?= $(shell id -u):$(shell id -g)
BUILD_DIR ?= dist
PROVIDER_BINARY ?= terraform-provider-adldap
PROVIDER_VERSION ?= 0.1.0
GOARCH ?= amd64

LDAP_NONTLS_URL ?= ldap://localhost:1389
LDAP_TLS_URL ?= ldaps://localhost:1636
LDAP_BIND_DN ?= cn=admin,dc=example,dc=com
LDAP_BIND_PASSWORD ?= admin
OPENTOFU ?= tofu
TF_ACC_ENV = TF_ACC=1 TF_ACC_TERRAFORM_PATH=$(OPENTOFU) TF_ACC_PROVIDER_NAMESPACE=lucidsoftware TF_ACC_PROVIDER_HOST=registry.opentofu.org

# Build the provider using the official Go image and write the binary to the host.
.PHONY: docker-build
docker-build:
	mkdir -p "$(BUILD_DIR)"
	$(DOCKER) run --rm --user "$(DOCKER_USER)" \
		-e GOOS=linux \
		-e GOARCH=$(GOARCH) \
		-e CGO_ENABLED=0 \
		-e GOCACHE=/tmp/gocache \
		-e GOMODCACHE=/tmp/gomodcache \
		-v "$(CURDIR):/workspace" \
		-w /workspace \
		"$(GO_IMAGE)" \
		sh -c 'go mod download && go run github.com/hashicorp/terraform-plugin-docs/cmd/tfplugindocs generate --provider-name=ldap --rendered-provider-name="LDAP" && go build -trimpath -o "/workspace/$(BUILD_DIR)/$(PROVIDER_BINARY)" .'

# Validate the Terraform examples against the provider binary built above.
.PHONY: docker-test
docker-test: docker-build
	$(DOCKER) run --rm --user "$(DOCKER_USER)" --entrypoint sh \
		-v "$(CURDIR):/workspace" \
		-w /workspace \
		"$(TERRAFORM_IMAGE)" \
		-c '\
			set -eu; \
			provider_dir="/tmp/provider-mirror/registry.terraform.io/lucidsoftware/adldap/$(PROVIDER_VERSION)/linux_$(GOARCH)"; \
			mkdir -p "$$provider_dir"; \
			cp "/workspace/$(BUILD_DIR)/$(PROVIDER_BINARY)" "$$provider_dir/$(PROVIDER_BINARY)_v$(PROVIDER_VERSION)"; \
			chmod +x "$$provider_dir/$(PROVIDER_BINARY)_v$(PROVIDER_VERSION)"; \
			printf "%s\n" \
				"provider_installation {" \
				"  filesystem_mirror {" \
				"    path = \"/tmp/provider-mirror\"" \
				"  }" \
				"}" > /tmp/terraform.rc; \
			export TF_CLI_CONFIG_FILE=/tmp/terraform.rc; \
			test_index=0; \
			for example_file in $$(find /workspace/examples -name "*.tf" | sort); do \
				test_dir="/tmp/terraform-tests/test-$$test_index"; \
				test_index=$$((test_index + 1)); \
				mkdir -p "$$test_dir"; \
				cp "$$example_file" "$$test_dir/example.tf"; \
				printf "%s\n" \
					"terraform {" \
					"  required_providers {" \
					"    ldap = {" \
					"      source  = \"lucidsoftware/adldap\"" \
					"      version = \"$(PROVIDER_VERSION)\"" \
					"    }" \
					"  }" \
					"}" > "$$test_dir/versions.tf"; \
				terraform -chdir="$$test_dir" init -backend=false -input=false; \
				terraform -chdir="$$test_dir" validate; \
				echo "validated: $$example_file"; \
			done'

# Run acceptance tests
.PHONY: testacc
testacc:
	$(TF_ACC_ENV) LDAP_URL=$(LDAP_NONTLS_URL) LDAP_BIND_DN=$(LDAP_BIND_DN) LDAP_BIND_PASSWORD=$(LDAP_BIND_PASSWORD) go test ./... -v $(TESTARGS) -timeout 120m
	$(TF_ACC_ENV) LDAP_URL=$(LDAP_TLS_URL) LDAP_BIND_DN=$(LDAP_BIND_DN) LDAP_BIND_PASSWORD=$(LDAP_BIND_PASSWORD) LDAP_TLS_INSECURE_VERIFY=true go test ./... -v $(TESTARGS) -timeout 120m
	$(TF_ACC_ENV) LDAP_URL=$(LDAP_NONTLS_URL) LDAP_BIND_DN=$(LDAP_BIND_DN) LDAP_BIND_PASSWORD=$(LDAP_BIND_PASSWORD) LDAP_TLS_INSECURE_VERIFY=true LDAP_TLS_USE_STARTTLS=true go test ./... -v $(TESTARGS) -timeout 120m
