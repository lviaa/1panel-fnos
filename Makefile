PANEL_VERSION ?= v2.2.3
IMAGE ?= 1panel-fnos:$(PANEL_VERSION)-dev
PLATFORM ?= linux/amd64

.PHONY: validate build smoke upstream-version

validate:
	bash ./scripts/validate.sh

build:
	docker buildx build \
		--load \
		--platform $(PLATFORM) \
		--build-arg PANEL_VERSION=$(PANEL_VERSION) \
		--build-arg VCS_REF=$$(git rev-parse --short HEAD 2>/dev/null || printf unknown) \
		--build-arg BUILD_DATE=$$(date -u +%Y-%m-%dT%H:%M:%SZ) \
		--build-arg SOURCE_URL=$${SOURCE_URL:-https://github.com/lviaa/1panel-fnos} \
		--tag $(IMAGE) .

smoke:
	bash ./scripts/smoke-test.sh $(IMAGE)

upstream-version:
	bash ./scripts/latest-version.sh
