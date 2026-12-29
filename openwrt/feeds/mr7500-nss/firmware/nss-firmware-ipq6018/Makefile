include $(TOPDIR)/rules.mk

PKG_NAME:=nss-firmware-ipq6018
PKG_VERSION:=12.5.210
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

RSTRIP:=:
STRIP:=:

MR7500_NSS_FW_DIR?=/home/zero/rea-projects/mr7500-blobs/nss
NSS_FW_BIN:=qca-nss0-retail-12.5.bin
NSS_FW_SHA256:=3c7708960681859a24d964895dff166f2336de8ccaae4ba9e7e39f272561ccee

define Package/nss-firmware-ipq60xx
  TITLE:=Qualcomm IPQ6018 NSS Firmware 12.5-210-CP.R (build-time staged)
  SECTION:=firmware
  CATEGORY:=Firmware
  DEPENDS:=@TARGET_qualcommax_ipq60xx
  PROVIDES:=nss-firmware nss-firmware-ipq60xx
endef

define Package/eip197-firmware-ipq60xx
  TITLE:=Inside Secure EIP-197 Inline Crypto Microcode (build-time staged)
  SECTION:=firmware
  CATEGORY:=Firmware
  DEPENDS:=@TARGET_qualcommax_ipq60xx
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile
	test -f "$(MR7500_NSS_FW_DIR)/$(NSS_FW_BIN)" || { echo "ERROR: Missing $(MR7500_NSS_FW_DIR)/$(NSS_FW_BIN)"; exit 1; }
	echo "$(NSS_FW_SHA256)  $(MR7500_NSS_FW_DIR)/$(NSS_FW_BIN)" | sha256sum -c -
	for f in ifpp.bin ipue.bin ofpp.bin opue.bin; do \
		test -f "$(MR7500_NSS_FW_DIR)/$$$$f" || { echo "ERROR: Missing $(MR7500_NSS_FW_DIR)/$$$$f"; exit 1; }; \
	done
endef

define Package/nss-firmware-ipq60xx/install
	$(INSTALL_DIR) $(1)/lib/firmware
	$(INSTALL_DATA) "$(MR7500_NSS_FW_DIR)/$(NSS_FW_BIN)" $(1)/lib/firmware/qca-nss0-retail.bin
	$(LN) qca-nss0-retail.bin $(1)/lib/firmware/qca-nss0.bin
endef

define Package/eip197-firmware-ipq60xx/install
	$(INSTALL_DIR) $(1)/lib/firmware
	$(INSTALL_DATA) "$(MR7500_NSS_FW_DIR)/ifpp.bin" $(1)/lib/firmware/ifpp.bin
	$(INSTALL_DATA) "$(MR7500_NSS_FW_DIR)/ipue.bin" $(1)/lib/firmware/ipue.bin
	$(INSTALL_DATA) "$(MR7500_NSS_FW_DIR)/ofpp.bin" $(1)/lib/firmware/ofpp.bin
	$(INSTALL_DATA) "$(MR7500_NSS_FW_DIR)/opue.bin" $(1)/lib/firmware/opue.bin
endef

$(eval $(call BuildPackage,nss-firmware-ipq60xx))
$(eval $(call BuildPackage,eip197-firmware-ipq60xx))
