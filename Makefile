ALPINE_TAG := 3.25

all: alpine-airgap-$(ALPINE_TAG)-x86_64.iso

clean:
	rm -f *.iso

alpine-airgap-$(ALPINE_TAG)-x86_64.iso: build.sh genapkovl-airgap.sh mkimg.airgap.sh
	./build.sh "$(ALPINE_TAG)"
