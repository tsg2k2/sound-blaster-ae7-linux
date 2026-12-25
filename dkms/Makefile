obj-m := snd-hda-codec-ca0132.o
snd-hda-codec-ca0132-y := ca0132.o

# Private HDA headers (not in the kernel headers package), one copy per
# kernel series; 7.2 uses the 7.3 copies. tools/ae7-check-headers.sh adds
# a series.
ae7-series := $(VERSION).$(PATCHLEVEL)
ae7-hdr := $(src)/hdr-$(if $(filter 7.2,$(ae7-series)),7.3,$(ae7-series))
ifeq ($(wildcard $(ae7-hdr)/hda_local.h),)
$(error no HDA header copies for Linux $(ae7-series) in $(ae7-hdr))
endif
ccflags-y += -I$(ae7-hdr)
