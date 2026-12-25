;;;; soc.lisp - the Switch's Tegra X1 (T210) as a bus: its physical memory map, its devices, the board around them.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The machine's hardware in a build with the devices switch (the lle
;;;; mode): physical addresses ([HEKATE] bdk/soc/t210.h; the T210 TRM
;;;; "Address Map", not read here: *unverified* beyond that use):
;;;;
;;;;   4000_0000h  IRAM, 256 KiB             8000_0000h  DRAM
;;;;   5000_0000h  host1x (its first 16 KiB: the sync points)
;;;;   7C01_0000h  TZRAM, 64 KiB (the secure monitor's; [AMS]
;;;;               secmon_memory_layout.hpp MemoryRegionPhysicalTzram)
;;;;   5420_0000h  DC (display A)            5430_0000h  DSI
;;;;   5450_0000h  TSEC                      6000_4000h  LIC/ICTLR (6x 256 B)
;;;;   5434_0000h  VIC, 5438_0000h NVJPG, 5448_0000h NVDEC, 544C_0000h NVENC
;;;;               (64 KiB each, minimal Falcon host regs, UNVERIFIED live boot)
;;;;   6000_5000h  TMR                       6000_6000h  CAR (clocks and resets)
;;;;   6000_D000h  GPIO
;;;;   6002_0000h  APB DMA (its channels at +1000h, 40h each; [T210TRM]
;;;;               21.2.6, [FREEBSDDT] 6002_0000h, 1400h bytes)
;;;;   7000_0000h  APB_MISC                  7000_3000h  PINMUX
;;;;   7000_6000h  UART-A to E (+0, +40h, +200h, +300h, +400h; [T210TRM] 2.1
;;;;               Table 1)
;;;;   7000_A000h  PWM (4 channels, stride 10h; UNVERIFIED live boot)
;;;;   7000_C000h  I2C1-6 (at +0, +400h, +500h, +700h, +1000h, +1100h)
;;;;   7000_D400h  SPI1-4 (+200h each; [T210TRM] 2.1 Table 1, "SPI 2B-1" to
;;;;               "SPI 2B-4")
;;;;   7000_E000h  RTC                       7000_E400h  PMC
;;;;   7000_F800h  FUSE                      7001_2000h  SE
;;;;   7001_9000h  MC (7001_C000h, 7001_D000h its channels)
;;;;   7001_B000h  EMC (7001_E000h, 7001_F000h its channels)
;;;;   700B_0000h  SDMMC1-4 (+200h each)
;;;;   7011_0000h  DFLL (CL-DVFS)
;;;;
;;;; IRAM, TZRAM and DRAM are the core's wide space at their physical addresses
;;;; (the devices' DMA reaches them there, src/dev/dev). A device window is
;;;; reached through its device's read and write functions with the byte
;;;; offset in the window (MC's and EMC's channel windows: MC's reach the
;;;; one MC, EMC's broadcast window writes both channels and reads the
;;;; first). A device page with no block described (5000_0000h-7FFF_FFFFh)
;;;; holds what is written to it, in the wide space, its page named once
;;;; (with --log 1); any other address reads 0 and drops writes.
;;;;
;;;; The board: SDMMC1 holds the SD card, whose slot drives GPIO PZ1 low
;;;; while a card is in it; I2C1 has the BQ24193 charger (6Bh), the MAX17050
;;;; fuel gauge (36h), the TMP451 sensor (4Ch) and the BM92T36 USB-PD
;;;; controller (18h); I2C5 has the MAX77620 PMIC
;;;; (3Ch) with its RTC (68h) and the MAX77621 CPU and GPU regulators (1Bh,
;;;; 1Ch) ([HEKATE]'s bdk/power and bdk/thermal drivers address them so);
;;;; SPI4 has the LSM6DS3H six-axis sensor on its chip select 0 (the
;;;; console's six-axis sensor, CAL0's ConsoleSixAxisSensorModuleType 1
;;;; ([SWITCHBREW] "Calibration"); SPI4 and chip select 0 are those Horizon's
;;;; Bus sysmodule drives, seen in its accesses: COMMAND 4060_0007h, CS_SEL
;;;; 0). UART-D has the Bluetooth controller, the BCM4356A3 (src/dev/net/bt),
;;;; on its line, its reset BT_RST on GPIO PH4, held while PH4 is low
;;;; ([SWITCHBREW] "Bus services": UartPort 1 UART-D "Bluetooth", the GPIO
;;;; pads BtRst H4 "Bluetooth Reset", ApWakeBt H3, BtWakeAp H5; [AMS]
;;;; gpio_internal_pad_map_combination.inc and gpio_initial_config_icosa.inc:
;;;; BtRst an output, low at start). ApWakeBt, the host's wake line to the
;;;; chip, is not followed (the chip never sleeps); BtWakeAp, the chip's to
;;;; the host, stays low. UART-A, B, C and E have a debug console each:
;;;; what is sent there is said as `nx uart:` lines (Hekate and Atmosphère
;;;; print on UART-A; B and C are the Joy-Con rails, no Joy-Con attached).
;;;;
;;;; The SoC's own small blocks are baseline devices (src/dev/dev) with what
;;;; their drivers wait for:
;;;;   * TMR: TIMERUS_CNTR_1US (10h) is the machine's microseconds;
;;;;   * RTC: MILLI_SECONDS (10h) the milliseconds of the current second,
;;;;     its read latching SECONDS (08h) into SHADOW_SECONDS (0Ch);
;;;;   * CAR: a PLL's BASE register (80h ... E8h, 5A4h, 5E8h) reads LOCK (27) while its
;;;;     ENABLE (30) is set; CLK_ENB_x_SET / _CLR and RST_DEV_x_SET / _CLR
;;;;     set and clear bits of CLK_OUT_ENB_x and RST_DEVICES_x, and read as
;;;;     them: "for reads, you can use either method to retrieve the
;;;;     reset/clock-enable state of each peripheral" ([T210TRM] 5.2.100;
;;;;     the offsets from 5.2.2-5.2.7, 5.2.87-5.2.111, 5.2.114-5.2.117,
;;;;     5.2.144-5.2.151; Horizon's pcv sets a clock and reads the SET
;;;;     register back); PLLU_BASE
;;;;     (C0h) and UTMIP_PLL_CFG0 (480h) start as the boot ROM's USB leaves
;;;;     them (SOC-RESET; the maintainer chose this state at reset,
;;;;     *(unverified)*);
;;;;   * APB_MISC: GP_HIDREV (804h) is read-only and gives the chip, 21h,
;;;;     major revision 1 (the T210; 2 is the T210B01), minor revision 2
;;;;     (19:16): A02, a Switch's revision ([LINUXFUSE], [NXDMESG]; minor 0
;;;;     is no revision); PP_STRAPPING_OPT_A (008h) is read-only (0 at reset);
;;;;   * FUSE: SKU_INFO (110h) 83h, the Switch's ODIN; RESERVED_ODM4 (1D8h)
;;;;     204h, an Icosa in production; the rest 0;
;;;;   * KFUSE: STATE (80h) done, its CRC passed;
;;;;   * PMC: PWRGATE_TOGGLE (30h) with START (8) turns the power partition
;;;;     its PARTID (4:0) names on or off in PWRGATE_STATUS (38h) at once,
;;;;     START reading 0 ([AMS] fusee_cpu.cpp PowerOnPartition waits on
;;;;     both); the rest reads back what was written;
;;;;   * PINMUX: reads back what was written; LOCK (bit 7) ignores subsequent
;;;;     writes to that register until reset.
;;;; The CCPLEX's blocks (the four Cortex-A57s' side; [AMS] fusee_cpu.cpp's
;;;; SetupCpu and StartCpu, secmon_memory_layout.hpp's windows):
;;;;   * GIC (5004_1000h distributor, 5004_2000h CPU interface): src/dev/irq/gic,
;;;;     each access with the CPU (SOC-CPU) and security (SOC-NS) the bus is
;;;;     given (the BPMP's: CPU 0, secure);
;;;;   * FLOW (6000_7000h): RAM_REPAIR (40h) REQ (0) is done at once, STS
;;;;     (1) set; the rest reads back what was written;
;;;;   * SB (6000_C000h): AA64_RESET_LOW (230h, bit 0 a flag) and HIGH
;;;;     (234h) are the CPUs' reset vector (SOC-CPU-RESET-VECTOR);
;;;;   * CAR's RST_CPUG_CMPLX_SET (450h) and _CLR (454h): the CPU complex's
;;;;     resets, all held at power on: CPURESETn (n), CORERESETn (16+n),
;;;;     NONCPURESET (29); SOC-CPU-RUNNING says when core n is out of reset
;;;;     and powered (CRAIL 0, C0NC 15 and its CEn: 14, 9, 10, 11);
;;;;   * SysCtr0 (700F_0000h): the system counter at CNTFID0 (20h; fusee
;;;;     writes 19.2 MHz), counting from CNTCV0/1 (08h, 0Ch) while CNTCR
;;;;     (00h) EN (0) is set (SOC-COUNTER: the CPUs' generic timers read it).
;;;; Time passes when the machine says (SOC-ADVANCE): a frame ends on the
;;;; display every 16 667 µs (60 Hz).

(in-package :sys.nx.soc)

(defconstant +iram+ #x40000000)
(defconstant +iram-size+ #x40000)
(defconstant +dram+ #x80000000)
(defconstant +irom+ #x00100000)
(defconstant +irom-size+ #x18000)
(defconstant +irom-vec-size+ #x40)
(defconstant +tzram+ #x7C010000)
(defconstant +tzram-size+ #x10000)
(defconstant +frame-us+ 16667)
(defconstant +bpmp-insns-per-us+ 32)
(defconstant +sd-overlay-base+ #x4000000000)   ; the SD card's write overlay in the wide space

(declaim (type (simple-array (unsigned-byte 8) (98304)) *soc-irom*)
         (type u32 *soc-irom-loaded* *soc-strap-opt-a* *usb1-rcm-entered*))
(defparameter *soc-irom* (make-array 98304 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *soc-irom-loaded* 0)
(defparameter *soc-strap-opt-a* 0)
(defparameter *usb1-rcm-entered* 0)

(declaim (type tegra-mc *mc*) (type tegra-emc *emc0* *emc1*) (type tegra-dc *dc* *dcb*) (type tegra-dsi *dsi*)
         (type tegra-se *se*) (type tegra-tsec *tsec*) (type tegra-gpio *gpio*) (type tegra-host1x *host1x*)
         (type tegra-dfll *dfll*) (type tegra-xusb *xusb*)
         (type tegra-i2c *i2c1* *i2c2* *i2c3* *i2c4* *i2c5* *i2c6*)
         (type tegra-spi *spi1* *spi2* *spi3* *spi4*)
         (type tegra-sdmmc *sdmmc1* *sdmmc2* *sdmmc3* *sdmmc4*)
         (type dev *car* *tmr* *rtc* *pmc* *misc* *pinmux* *fuse* *bpcache* *mselect*
               *sor1* *dpaux1* *soctherm* *mipi-cal* *res-sema* *arb-sema* *ipatch* *usb1* *actmon* *qspi* *flow* *sb* *sysctr*)
         (type tegra-uart *uarta* *uartb* *uartc* *uartd* *uarte*)
         (type serial-console *cona* *conb* *conc* *cone*) (type bt-hci *bt*) (type tegra-apbdma *apbdma*)
         (type gic *gic*) (type u32 *cpug-rst* *soc-cpu* *soc-ns* *soc-tzram-denied* *soc-tzdram-denied*
               *soc-pmc-reset-req* *soc-pmc-reset-src*)
         (type u32 *rtc-sec-off* *rtc-shadow-sec* *rtc-sec-alarm0* *rtc-alarm1* *rtc-ms-alarm0*
               *rtc-armed* *rtc-intr-mask* *rtc-intr-status* *soc-rtc-line*)
         (type u64 *ctr-base* *ctr-us* *ctr-soc-us* *ctr-ticks-soc* *ctr-ticks-us* *soc-ctr-gen*
               *soc-touch-gen* *soc-halt-gen*)
         (type u64 *soc-us* *soc-next-frame* *dram-size*) (type u32 *soc-unmapped*))
(defparameter *mc* (make-tegra-mc))
(defparameter *apbdma* (make-tegra-apbdma))
(defparameter *emc0* (make-tegra-emc))
(defparameter *emc1* (make-tegra-emc))
(defparameter *dc* (make-tegra-dc))
(defparameter *dcb* (make-tegra-dc))
(defparameter *dsi* (make-tegra-dsi))
(defparameter *se* (make-tegra-se))
(defparameter *tsec* (make-tegra-tsec))
(defparameter *host1x* (make-tegra-host1x))
(defparameter *dfll* (make-tegra-dfll))
(defparameter *xusb* (make-tegra-xusb))
(defparameter *gpio* (make-tegra-gpio))
(defparameter *i2c1* (make-tegra-i2c))
(defparameter *i2c2* (make-tegra-i2c))
(defparameter *i2c3* (make-tegra-i2c))
(defparameter *i2c4* (make-tegra-i2c))
(defparameter *i2c5* (make-tegra-i2c))
(defparameter *i2c6* (make-tegra-i2c))
(defparameter *spi1* (make-tegra-spi))
(defparameter *spi2* (make-tegra-spi))
(defparameter *spi3* (make-tegra-spi))
(defparameter *spi4* (make-tegra-spi))
(defparameter *sdmmc1* (make-tegra-sdmmc))
(defparameter *sdmmc2* (make-tegra-sdmmc))
(defparameter *sdmmc3* (make-tegra-sdmmc))
(defparameter *sdmmc4* (make-tegra-sdmmc))
(defparameter *car* (make-dev))
(defparameter *tmr* (make-dev))
(defparameter *rtc* (make-dev))
(defparameter *pmc* (make-dev))
(defparameter *misc* (make-dev))
(defparameter *pinmux* (make-dev))
(declaim (type u32 *kfuse-keyaddr* *kfuse-curaddr*)
         (type (simple-array (unsigned-byte 32) (144)) *kfuse-keys*))
(defparameter *kfuse-keyaddr* 0)
(defparameter *kfuse-curaddr* 0)
(defparameter *kfuse-keys* (make-array 144 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *fuse* (make-dev))
(defparameter *bpcache* (make-dev))     ; the BPMP's cache controller
(defparameter *mselect* (make-dev))     ; T210 MSELECT (5006_0000h..5006_0FFFh)
(defparameter *sor1* (make-dev))        ; T210 SOR1 (5458_0000h..545B_FFFFh)
(defparameter *dpaux1* (make-dev))      ; T210 DPAUX1 (545C_0000h..545F_FFFFh)
(defparameter *soctherm* (make-dev))    ; T210 SOCTHERM (700E_2000h..700E_2FFFh)
(defparameter *mipi-cal* (make-dev))    ; T210 MIPI_CAL (700E_3000h..700E_3FFFh)
(defparameter *res-sema* (make-dev))    ; T210 RES_SEMA (6000_1000h..6000_1FFFh)
(defparameter *arb-sema* (make-dev))    ; T210 ARB_SEMA (6000_2000h..6000_2FFFh)
(defparameter *ipatch* (make-dev))      ; T210 IPATCH (6001_DC00h..6001_DFFFh)
(defparameter *usb1* (make-dev))        ; T210 USB1/USBD (7D00_0000h..7D00_3FFFh)
(defparameter *actmon* (make-dev))      ; T210 ACTMON (6000_C800h..6000_CBFFh)
(defparameter *qspi* (make-dev))        ; T210 QSPI (7041_0000h..7041_0FFFh)
(defparameter *gic* (make-gic))
;; the master of an access to the APE's window (ape.lisp): 0 the CCPLEX, 1 the ADSP (sys/nx/adsp sets it)
(declaim (type u32 *ape-master*))
(defparameter *ape-master* 0)
(defparameter *flow* (make-dev))        ; the flow controller
(defparameter *sb* (make-dev))          ; the secure boot block
(defparameter *sysctr* (make-dev))      ; the system counter
(defparameter *uarta* (make-tegra-uart))
(defparameter *uartb* (make-tegra-uart))
(defparameter *uartc* (make-tegra-uart))
(defparameter *uartd* (make-tegra-uart))
(defparameter *uarte* (make-tegra-uart))
(defparameter *cona* (make-serial-console))   ; the debug consoles on UART-A, B, C, E
(defparameter *conb* (make-serial-console))
(defparameter *conc* (make-serial-console))
(defparameter *cone* (make-serial-console))
(defparameter *bt* (make-bt-hci))             ; the Bluetooth controller on UART-D
(defparameter *cpug-rst* #xFFFFFFFF)    ; RST_CPUG_CMPLX: the CPU complex's resets, 1 held
(defparameter *soc-cpu* 0)              ; the CPU of the access the bus makes (for the GIC's banks)
(defparameter *soc-ns* 0)               ; its security: 1 non-secure
(defparameter *soc-tzram-denied* 0)     ; denied NS accesses to TZRAM (UNVERIFIED live boot)
(defparameter *soc-tzdram-denied* 0)    ; denied NS accesses to TZDRAM/carveouts (UNVERIFIED live boot)
(defparameter *soc-pmc-reset-req* 0)    ; PMC_CNTRL MAIN_RST / WDT reset latch (UNVERIFIED live boot)
(defparameter *soc-pmc-reset-src* 0)    ; PMC_RST_STATUS source: 0=POR, 1=WATCHDOG, 3=SW_MAIN (UNVERIFIED live boot)
(defparameter *pmc-reboot-save* (make-array 768 :element-type '(unsigned-byte 32) :initial-element 0))
(declaim (type (simple-array (unsigned-byte 32) (768)) *pmc-reboot-save*))
(defparameter *fuse-reboot-save* (make-array +dev-words+ :element-type '(unsigned-byte 32) :initial-element 0))
(declaim (type (simple-array (unsigned-byte 32) (4096)) *fuse-reboot-save*))
;; T210 RTC alarm state (7000_E000h, UNVERIFIED live boot)
(defparameter *rtc-sec-off* 0)
(defparameter *rtc-shadow-sec* 0)
(defparameter *rtc-sec-alarm0* 0)
(defparameter *rtc-alarm1* 0)
(defparameter *rtc-ms-alarm0* 0)
(defparameter *rtc-armed* 0)
(defparameter *rtc-intr-mask* 0)
(defparameter *rtc-intr-status* 0)
(defparameter *soc-rtc-line* 0)
(defparameter *ctr-base* 0)             ; SysCtr0's count at *CTR-US*
(defparameter *ctr-us* 0)
(defparameter *ctr-soc-us* 0)           ; the *SOC-US* that *CTR-TICKS-SOC* was taken at
(defparameter *ctr-ticks-soc* 0)        ; CTR-TICKS of *SOC-US*, kept as time advances
(defparameter *ctr-ticks-us* 0)         ; CTR-TICKS of *CTR-US*
(defparameter *soc-ctr-gen* 0)          ; changes whenever soc-counter may change
(declaim (type u8 *soc-wait-hint*))
(defparameter *soc-touch-gen* 0)         ; changes when a device register or SoC control changes
(defparameter *soc-halt-gen* 0)          ; changes when BPMP halt/LIC COP lines/ADSP CAR/PMC/FLOW change
(defparameter *soc-wait-hint* 0)         ; 1 when a declared quiet register was read outside a proof

(declaim (inline soc-halt-bump))
(defun soc-halt-bump ()
  "bump *SOC-HALT-GEN* whenever a source that can end a BPMP halt, wake ADSP, or reset the SoC changes"
  (setq *soc-halt-gen* (wrap 64 (+ *soc-halt-gen* 1)))
  nil)
;; the keys a TSEC keygen firmware leaves in the SE (an HLE answer, an open issue: dev/soc/tegra/tsec.lisp):
;; words 0-3 the TSEC key (slot 12), 4-7 the TSEC root key (slot 13), from --keys (soc/boot.lisp); words
;; 8-11 the secure boot key (the fuses' SBK, which the boot ROM leaves in slot 14: SOC-SBK)
(declaim (type (simple-array (unsigned-byte 32) (12)) *tsec-keys*))
(defparameter *tsec-keys* (make-array 12 :element-type '(unsigned-byte 32) :initial-element 0))
(declaim (type u64 *soc-last-read*))
(defparameter *soc-last-read* 0)        ; the last device register read (where a driver waits)
(defparameter *soc-us* 0)                 ; the machine's time in microseconds
(defparameter *soc-next-frame* +frame-us+)
(defparameter *soc-unmapped* 0)           ; accesses that reached no device
(defparameter *dram-size* #x100000000)    ; 4 GiB, the original Switch's

;; T210 TMR0..TMR9 (PTV/PCR) + SHARED_INTR_STATUS (1A0h), UNVERIFIED beyond TIMERUS_CNTR_1US (10h)
(declaim (type (simple-array (unsigned-byte 32) (10)) *tmr-ptv* *tmr-cnt*)
         (type u32 *tmr-irq* *soc-tmr-lines*))
(defparameter *tmr-ptv* (make-array 10 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *tmr-cnt* (make-array 10 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *tmr-irq* 0)
(defparameter *soc-tmr-lines* 0)

;; T210 WDT0..WDT4 (6000_5100h-6000_519Fh, stride 20h): CONFIG/STATUS/COMMAND/UNLOCK_PATTERN (UNVERIFIED live boot)
(declaim (type (simple-array (unsigned-byte 32) (5)) *wdt-cfg* *wdt-status* *wdt-unlocked*))
(defparameter *wdt-cfg* (make-array 5 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *wdt-status* (make-array 5 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *wdt-unlocked* (make-array 5 :element-type '(unsigned-byte 32) :initial-element 0))

;; T210 LIC/ICTLR (6 controllers at 6000_4000h-6000_45FFh, 256 bytes each), UNVERIFIED live boot
(declaim (type (simple-array (unsigned-byte 32) (6))
               *lic-virq-cpu* *lic-vfiq-cpu* *lic-isr* *lic-fir*
               *lic-ier* *lic-iep-class* *lic-cop-iep-class* *lic-cpu-ier* *lic-cop-ier*))
(defparameter *lic-virq-cpu* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-vfiq-cpu* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-isr* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-fir* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-ier* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-iep-class* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-cop-iep-class* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-cpu-ier* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *lic-cop-ier* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
;; pending VIRQ_COP/VFIQ_COP outputs, kept with the LIC registers
(declaim (type u32 *lic-cop-irq-line* *lic-cop-fiq-line*))
(defparameter *lic-cop-irq-line* 0)
(defparameter *lic-cop-fiq-line* 0)

;; T210 EVP (Exception Vectors, 6000_F000h-6000_F3FFh, 256 u32 registers) + FLOW_CTLR_HALT_COP_EVENTS
;; (6000_7004h). Standard COP vector offsets (#x200..#x21C): RESET, UNDEF, SWI, PREFETCH_ABORT,
;; DATA_ABORT, RSVD, IRQ, FIQ. UNVERIFIED live boot.
(declaim (type (simple-array (unsigned-byte 32) (256)) *evp-regs*)
         (type u32 *flow-cop-halt-reg* *flow-cpu-halted* *flow-cpu-pwrgated*)
         (type (unsigned-byte 8) *flow-cop-halted*))
(defparameter *evp-regs* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *flow-cop-halt-reg* 0)
(defparameter *flow-cop-halted* 0)
(defparameter *flow-cpu-halted* 0)
(defparameter *flow-cpu-pwrgated* 0)

;; T210 PWM controller (7000_A000h): 4 channels PWM_CSR_0..3 at stride 10h (+00h..+30h), UNVERIFIED live boot.
(declaim (type (simple-array (unsigned-byte 32) (4)) *pwm-csr*))
(defparameter *pwm-csr* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))

;; T210 Falcon media engines: 0=VIC (5434_0000h), 1=NVJPG (5438_0000h),
;; 2=NVDEC (5448_0000h), 3=NVENC (544C_0000h). Minimal host regs, UNVERIFIED live boot.
(declaim (type (simple-array (unsigned-byte 32) (4))
               *media-irqstat* *media-irqmask* *media-cpuctl* *media-bootvec*
               *media-dmactl* *media-mailbox0* *media-mailbox1* *media-scratch*))
(defparameter *media-irqstat* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *media-irqmask* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *media-cpuctl* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *media-bootvec* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *media-dmactl* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *media-mailbox0* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *media-mailbox1* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *media-scratch* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))

(defconstant +port-h+ 7)
(defconstant +port-k+ 10)
(defconstant +port-x+ 23)
(defconstant +port-y+ 24)
(defconstant +port-z+ 25)

(defmacro soc-reset-devices ()
  `(progn ,@(mapcar (lambda (d) `(dev-reset ,d))
                    '(*mc* *emc0* *emc1* *dc* *dcb* *dsi* *tsec*
                      *car* *tmr* *rtc* *pmc* *misc* *pinmux* *fuse* *bpcache* *mselect*
                      *sor1* *dpaux1* *soctherm* *mipi-cal* *res-sema* *arb-sema* *ipatch* *usb1* *actmon* *qspi* *flow* *sb* *sysctr*))))

(defun soc-init-evp-defaults ()
  "initialize T210 EVP_CPU_*_VECTOR (100h..11Ch) and EVP_COP_*_VECTOR (200h..21Ch) to iROM hardware defaults 0010_0000h..0010_001Ch"
  (dotimes (i 8)
    (let ((vec (+ +irom+ (ash i 2))))
      (declare (type u32 vec))
      (setf (aref *evp-regs* (+ #x40 i)) vec
            (aref *evp-regs* (+ #x80 i)) vec)))
  nil)

(defun soc-reset-core ()
  "reset SoC devices, buses, and timers without clearing the loaded iROM image"
  (soc-reset-devices)
  (tgpio-reset *gpio*)
  (ti2c-reset *i2c1*) (ti2c-reset *i2c2*) (ti2c-reset *i2c3*)
  (ti2c-reset *i2c4*) (ti2c-reset *i2c5*) (ti2c-reset *i2c6*)
  (tmc-reset *mc*)
  (temc-reset *emc0*)
  (temc-reset *emc1*)
  (ttsec-reset *tsec*)
  (gic-reset *gic*)
  (th1x-reset *host1x*)
  (tdc-frame-syncpt-done *dc*)
  (tdc-frame-syncpt-done *dcb*)
  (tdsi-reset *dsi*)
  (tdfll-reset *dfll*)
  (txusb-reset *xusb*)
  (tgm20b-reset)
  (ape-reset)
  (setq *cpug-rst* #xFFFFFFFF *soc-cpu* 0 *soc-ns* 0 *soc-tzram-denied* 0 *soc-tzdram-denied* 0
        *soc-pmc-reset-req* 0 *soc-pmc-reset-src* 0
        *rtc-sec-off* 0 *rtc-shadow-sec* 0 *rtc-sec-alarm0* 0 *rtc-alarm1* 0 *rtc-ms-alarm0* 0
        *rtc-armed* 0 *rtc-intr-mask* 0 *rtc-intr-status* 0 *soc-rtc-line* 0
        *ctr-base* 0 *ctr-us* 0 *ctr-soc-us* 0 *ctr-ticks-soc* 0 *ctr-ticks-us* 0 *soc-lines* 0)
  (tsdmmc-reset *sdmmc1*) (tsdmmc-reset *sdmmc2*) (tsdmmc-reset *sdmmc3*) (tsdmmc-reset *sdmmc4*)
  (sdhci-attach *sdmmc1*) (sdhci-attach *sdmmc2*) (sdhci-attach *sdmmc3*) (sdhci-attach *sdmmc4*)
  ;; their ASID registers in the MC ([AMS] tegra_mc.hpp MC_SMMU_SDMMC1A_ASID ..)
  (setf (sdhci-client *sdmmc1*) #xA94 (sdhci-client *sdmmc2*) #xA98
        (sdhci-client *sdmmc3*) #xA9C (sdhci-client *sdmmc4*) #xAA0)
  (tse-reset *se*)
  (tspi-reset *spi1*) (tspi-reset *spi2*) (tspi-reset *spi3*) (tspi-reset *spi4*)
  (spi-attach (tspi-bus *spi4*) 0 +lsm6ds3h+)
  (tuart-reset *uarta*) (tuart-reset *uartb*) (tuart-reset *uartc*) (tuart-reset *uartd*) (tuart-reset *uarte*)
  (tapb-reset *apbdma*)
  (setq *soc-dma-lines* 0 *soc-host1x-irq* 0 *soc-mc-line* 0 *soc-emc-line* 0)
  (serial-console-clear *cona*) (serial-console-clear *conb*) (serial-console-clear *conc*)
  (serial-console-clear *cone*)
  (bt-attach *bt* +bcm4356a3+)
  (let ((b1 (ti2c-bus *i2c1*)) (b5 (ti2c-bus *i2c5*)))
    (i2c-attach b1 #x6B +bq24193+)
    (i2c-attach b1 #x36 +max17050+)
    (i2c-attach b1 #x4C +tmp451+)
    (i2c-attach b1 #x18 +bm92t36+)
    (i2c-attach b5 #x3C +max77620+)
    (i2c-attach b5 #x68 +max77620-rtc+)
    (i2c-attach b5 #x1B +max77621+)
    (i2c-attach b5 #x1C +max77621+))
  ;; the SD slot's card detect: high (pulled up) with no card
  (tgpio-drive *gpio* +port-z+ 2 1)
  ;; the pads Horizon's pinmux pulls up (58h at 7000_3230h-323Ch: PULL_UP, [HEKATE] bdk/soc/pinmux.h),
  ;; with nothing on the board driving them low: BUTTON_POWER_ON PX5, VOL_UP PX6, VOL_DOWN PX7 (active
  ;; low, [HEKATE] bdk/utils/btn.c: released) and BUTTON_SLIDE_SW PY0, which Horizon takes as an active-low
  ;; level interrupt (its INT_LVL 0): idle *(the pad's use on the Switch unverified)*
  (tgpio-drive *gpio* +port-x+ #xE0 1)
  (tgpio-drive *gpio* +port-y+ 1 1)
  ;; the BM92T36's alert, PK4 ([L4TDTS] tegra210-odin-pmic.dtsi): driven from ALERT_STATUS (active low, UNVERIFIED)
  (setq *soc-pd-alert* 2)
  (soc-pd-alert)
  (soc-bt-reset-line)
  ;; PMC GPU_RG_CNTRL (2D4h): RAIL_CLAMP set at reset, the GPU rail clamped until pcv removes it ([T210TRM]
  ;; 12.6.178, 12.4.8)
  (setf (dev-reg *pmc* #x2D4) 1)
  (setf (dev-reg *misc* #x804) (logior (ash 2 16) (ash #x21 8) (ash 1 4)))
  ;; APB_MISC PP_STRAPPING_OPT_A (008h): read-only hardware strapping value (default 0)
  (setf (dev-reg *misc* #x008) *soc-strap-opt-a*)
  ;; the fuses: FUSE_FUSECTRL starts in STATE_IDLE (4 << 16); SKU_INFO (110h) 83h, the Switch's T210 (ODIN):
  ;; Minerva checks it ([HEKATE] modules/hekate_libsys_minerva, mtc_mc_emc_regs.h SKU_ODIN)
  (setf (dev-reg *fuse* #x000) #x00040000)
  (setf (dev-reg *fuse* #x110) #x83)
  ;; RESERVED_ODM4 (1D8h): 204h, an Icosa (hardware type bit 2) in production (state bit 9), DRAM id 0;
  ;; Atmosphere's fusee decodes these and stops on an undefined type ([AMS] libexosphere fuse_api.cpp)
  (setf (dev-reg *fuse* #x1D8) #x204)
  (setq *kfuse-keyaddr* 0 *kfuse-curaddr* 0)
  (dotimes (i 144) (setf (aref *kfuse-keys* i) 0))
  ;; CAR OSC_CTRL (050h): 5000_0000h (5 << 28), 38.4 MHz Switch T210 crystal
  (setf (dev-reg *car* #x050) #x50000000)
  ;; the USB clocks the boot ROM leaves (its RCM speaks USB): PLLU_BASE (C0h) enabled, DIVP 1, DIVN 25, DIVM 2
  ;; (480 MHz from 38.4 MHz), and UTMIP_PLL_CFG0 (480h) DIVN 25 (23:16), DIVM 1 (15:8). Horizon's boot
  ;; checks these values and reboots when they differ ([AMS] boot_check_clock.cpp); that the boot ROM sets
  ;; them, and PLLU's ENABLE, are *(unverified)*
  (setf (dev-reg *car* #xC0) (logior (ash 1 30) (ash 1 16) (ash 25 8) 2)
        (dev-reg *car* #x480) (logior (ash 25 16) (ash 1 8)))
  ;; the CPU clock's registers that pcv reads, at their reset values ([T210TRM] 5.2.99, 5.2.197, 5.2.207,
  ;; 5.2.245, 5.2.246): DFLL_BASE (2F4h) DVFS_DFLL_RESET (0) asserted; PLLX_MISC_3 (518h) IDDQ (3) set;
  ;; PLLX_HW_CTRL_CFG (548h) SWCTL (0) set; CLK_SOURCE_DVFS_REF and _SOC (62Ch, 630h) D000_0000h
  (setf (dev-reg *car* #x2F4) 1 (dev-reg *car* #x518) 8 (dev-reg *car* #x548) 1
        (dev-reg *car* #x62C) #xD0000000 (dev-reg *car* #x630) #xD0000000)
  ;; SOCTHERM (700E_2000h): SENSOR_TEMP1 (088h) and SENSOR_TEMP2 (08Ch) reset to 0460_0460h (UNVERIFIED live boot)
  (setf (dev-reg *soctherm* #x088) #x04600460
        (dev-reg *soctherm* #x08C) #x04600460)
  ;; MC (7001_9000h): EMEM_CFG (050h) holds DRAM size in MiB (4096 MiB on Switch T210; UNVERIFIED live boot)
  (setf (dev-reg *mc* #x050) (ldb (byte 32 0) (ash *dram-size* -20)))
  ;; QSPI (7041_0000h): COMMAND1 (000h), TRANS_STATUS (010h), FIFO_STATUS (014h) reset defaults (UNVERIFIED live boot)
  (setf (dev-reg *qspi* #x000) #x43C00000
        (dev-reg *qspi* #x010) #x00FF0000
        (dev-reg *qspi* #x014) #x00400005)
  (setf *soc-us* 0 *soc-next-frame* +frame-us+ *soc-unmapped* 0 *soc-last-unmapped* 0
        *soc-ctr-gen* (wrap 64 (+ *soc-ctr-gen* 1))
        *tmr-irq* 0 *soc-tmr-lines* 0 *usb1-rcm-entered* 0)
  (dotimes (i 10) (setf (aref *tmr-ptv* i) 0 (aref *tmr-cnt* i) 0))
  (dotimes (i 5) (setf (aref *wdt-cfg* i) 0 (aref *wdt-status* i) 0 (aref *wdt-unlocked* i) 0))
  (dotimes (i 6)
    (setf (aref *lic-virq-cpu* i) 0 (aref *lic-vfiq-cpu* i) 0
          (aref *lic-isr* i) 0 (aref *lic-fir* i) 0 (aref *lic-ier* i) 0
          (aref *lic-iep-class* i) 0 (aref *lic-cop-iep-class* i) 0
          (aref *lic-cpu-ier* i) 0 (aref *lic-cop-ier* i) 0))
  (setq *lic-cop-irq-line* 0 *lic-cop-fiq-line* 0)
  (dotimes (i 256) (setf (aref *evp-regs* i) 0))
  (when (= *soc-irom-loaded* 1) (soc-init-evp-defaults))
  (setq *flow-cop-halt-reg* 0 *flow-cop-halted* 0
        *flow-cpu-halted* 0 *flow-cpu-pwrgated* 0)
  (dotimes (i 4)
    (setf (aref *pwm-csr* i) 0
          (aref *media-irqstat* i) 0 (aref *media-irqmask* i) 0
          (aref *media-cpuctl* i) 0 (aref *media-bootvec* i) 0
          (aref *media-dmactl* i) 0 (aref *media-mailbox0* i) 0
          (aref *media-mailbox1* i) 0 (aref *media-scratch* i) 0))
  (dotimes (i 6144) (setf (aref *soc-pages-said* i) 0))
  (setq *soc-touch-gen* (wrap 64 (+ *soc-touch-gen* 1))
        *soc-wait-hint* 0)
  (soc-halt-bump)
  nil)

(defun soc-reset ()
  "the SoC and the board as the boot ROM leaves them for a payload: devices at reset, the board's chips on
   their buses, the time at 0"
  (setq *soc-irom-loaded* 0)
  (soc-reset-core)
  ;; clear loaded iROM image on coldboot reset
  (dotimes (i +irom-size+) (setf (aref *soc-irom* i) 0))
  nil)

(defun soc-insert-sd (path len)
  "the SD card's backing image (raw or Android sparse): the host file named by the LEN bytes at flat PATH,
   its writes held in an overlay for the run -> 1, 0 when it cannot be opened"
  (declare (type u32 path len))
  (let ((r (sd-insert (sdhci-card *sdmmc1*) path len)))
    (when (= r 1)
      (tgpio-drive *gpio* +port-z+ 2 0)
      ;; the card's writes: an overlay in the wide space, sparse, for the run (src/dev/storage/sdcard)
      (sd-set-overlay (sdhci-card *sdmmc1*) +sd-overlay-base+))
    r))

(defun soc-share-emmc (sector)
  "the eMMC on SDMMC4: the SD card's image from SECTOR, laid out as an emuMMC (src/dev/storage/sdcard), its blocks and
   writes the card's -> 1, 0 when the card has no image there"
  (declare (type u64 sector))
  (sd-mmc-share (sdhci-card *sdmmc4*) (sdhci-card *sdmmc1*) sector))

(defun soc-insert-emmc (path len)
  "the eMMC on SDMMC4: the host file named by the LEN bytes at flat PATH (BOOT0, BOOT1, the user area); no write
   overlay (the wide space holds one card's): its writes refused -> 1, 0 when it cannot be opened"
  (declare (type u32 path len))
  (sd-mmc-insert (sdhci-card *sdmmc4*) path len))

;; The devices' interrupt lines on the GIC's shared ones (SPI n is interrupt 32 + n): SDMMC1-4 14, 15,
;; 19, 31, the DC 73, GPIO banks A-H 32-35, 55, 87, 89, 125, I2C1-6 38, 84, 92, 120, 53, 63
;; ([FREEBSDDT] tegra210.dtsi); SPI1-4 59, 82, 83, 93 ([T210TRM] 3.2, Tables 8 and 9); the SE 58
;; ([AMS] secmon_setup.cpp, SecurityEngineInterruptId 90); UART-A to D 36, 37, 46, 90 ([T210TRM] 3.2 Tables 7-9,
;; [FREEBSDDT]; UART-E has no line in either: none is wired). Told to the GIC when they change, each
;; microsecond of the machine's time.
(declaim (type u32 *soc-lines*))
(defparameter *soc-lines* 0)

;; the APB DMA's 32 channel lines at SPI 104 + n ([FREEBSDDT] tegra210.dtsi, apbdma's interrupts), told to the
;; GIC and LIC when they change
(declaim (type u32 *soc-dma-lines*))
(defparameter *soc-dma-lines* 0)

;; T210 HOST1X_SYNCPT_CPU0 IRQ: SPI 65 (GIC IRQ 32 + 65 = 97, UNVERIFIED live boot)
(declaim (type u8 *soc-host1x-irq*))
(defparameter *soc-host1x-irq* 0)

(defmacro soc-line (bit spi level)
  `(let ((l (if (/= 0 ,level) 1 0)))
     (unless (= l (ldb (byte 1 ,bit) *soc-lines*))
       (setq *soc-lines* (logxor *soc-lines* ,(ash 1 bit)))
       (gic-spi *gic* ,(+ 32 spi) l)
       (lic-set-irq ,spi l))))

(defmacro define-soc-lines (binds &body lines)
  "SOC-LINES-NOW, the devices' levels as they are, a bit each, and SOC-LINES-SYNC, which tells the GIC and the LIC
   those that changed; each of LINES is (SPI LEVEL), its bit its place, under BINDS"
  `(progn
     (defun soc-lines-now ()
       (let ,binds
         (logior ,@(loop for (nil level) in lines for bit from 0
                         collect `(if (/= 0 ,level) ,(ash 1 bit) 0)))))
     (defun soc-lines-sync ()
       (let ((now (soc-lines-now)))
         (declare (type u32 now))
         (unless (= now *soc-lines*)
           ,@(loop for (spi nil) in lines for bit from 0
                   collect `(soc-line ,bit ,spi (ldb (byte 1 ,bit) now)))))
       nil)))

(declaim (type u32 *soc-pd-alert*))
(defparameter *soc-pd-alert* 1)

(defun soc-pd-alert-now ()
  "the BM92T36's ALERT pad (PK4): low while its ALERT_STATUS (02h) has a bit set *(active low: unverified; usb
   reads the pad and, while it is low, ALERT_STATUS)*"
  (let* ((b1 (ti2c-bus *i2c1*)) (i (i2c-find b1 #x18)))
    (if (or (= i #xFF) (= (i2c-reg16 b1 i #x02) 0)) 1 0)))

(defun soc-pd-alert ()
  "the ALERT pad driven as the chip holds it"
  (let ((v (soc-pd-alert-now)))
    (declare (type u32 v))
    (unless (= v *soc-pd-alert*)
      (setq *soc-pd-alert* v)
      (tgpio-drive *gpio* +port-k+ #x10 v)))
  nil)

(defun lic-cop-sync ()
  "refresh the cached VIRQ_COP and VFIQ_COP outputs from the six controllers"
  (let ((irq 0) (fiq 0))
    (declare (type u32 irq fiq))
    (dotimes (i 6)
      (let ((pending (logior (aref *lic-isr* i) (aref *lic-fir* i)))
            (ier (aref *lic-cop-ier* i))
            (cls (aref *lic-cop-iep-class* i)))
        (declare (type u32 pending ier cls))
        (when (/= (logand pending ier (wrap 32 (lognot cls))) 0) (setq irq 1))
        (when (/= (logand pending ier cls) 0) (setq fiq 1))))
    (when (or (/= irq *lic-cop-irq-line*) (/= fiq *lic-cop-fiq-line*))
      (setq *lic-cop-irq-line* irq *lic-cop-fiq-line* fiq)
      (soc-halt-bump)))
  nil)

(defun lic-sync-idx (idx)
  (declare (type u32 idx))
  (let ((pending (logior (aref *lic-isr* idx) (aref *lic-fir* idx)))
        (cpu-ier (aref *lic-cpu-ier* idx))
        (cpu-cls (aref *lic-iep-class* idx)))
    (declare (type u32 pending cpu-ier cpu-cls))
    (setf (aref *lic-virq-cpu* idx) (logand pending cpu-ier (wrap 32 (lognot cpu-cls)))
          (aref *lic-vfiq-cpu* idx) (logand pending cpu-ier cpu-cls))
    (lic-cop-sync))
  nil)

(defun lic-set-irq (irq level)
  "set or clear T210 LIC/ICTLR ISR bit for IRQ (0..191) (UNVERIFIED live boot)"
  (declare (type u32 irq level))
  (when (< irq 192)
    (let* ((idx (ash irq -5))
           (bit (ash 1 (logand irq 31)))
           (old (aref *lic-isr* idx))
           (new (if (/= level 0)
                    (logior old bit)
                    (logand old (wrap 32 (lognot bit))))))
      (declare (type u32 idx bit old new))
      (setf (aref *lic-isr* idx) new)
      (lic-sync-idx idx)))
  nil)

(declaim (inline lic-cop-irq-pending-p lic-cop-fiq-pending-p))
(defun lic-cop-irq-pending-p ()
  "1 if any T210 LIC/ICTLR controller has a pending VIRQ_COP, else 0 (UNVERIFIED live boot)"
  *lic-cop-irq-line*)

(defun lic-cop-fiq-pending-p ()
  "1 if any T210 LIC/ICTLR controller has a pending VFIQ_COP, else 0 (UNVERIFIED live boot)"
  *lic-cop-fiq-line*)

;; the six controllers, 256 bytes each; a write anywhere in one of them makes its VIRQ_CPU and VFIQ_CPU again
(defdevice t210-lic :size #x1000 :width 32 :lanes t :aligned t
  :rest 0
  :rest-write ((when (< (ash off -8) 6) (lic-sync-idx (ash off -8)))))
(defdevreg t210-lic virq-cpu (#x0 :count 6 :stride #x100) :access :ro
  :read (logand (logior (aref *lic-isr* i) (aref *lic-fir* i))
                (aref *lic-cpu-ier* i) (wrap 32 (lognot (aref *lic-iep-class* i))))
  :write ((lic-sync-idx i)))
(defdevreg t210-lic virq-cop (#x4 :count 6 :stride #x100) :access :ro
  :read (logand (logior (aref *lic-isr* i) (aref *lic-fir* i))
                (aref *lic-cop-ier* i) (wrap 32 (lognot (aref *lic-cop-iep-class* i))))
  :write ((lic-sync-idx i)))
(defdevreg t210-lic vfiq-cpu (#x8 :count 6 :stride #x100) :access :ro
  :read (logand (logior (aref *lic-isr* i) (aref *lic-fir* i)) (aref *lic-cpu-ier* i) (aref *lic-iep-class* i))
  :write ((lic-sync-idx i)))
(defdevreg t210-lic vfiq-cop (#xC :count 6 :stride #x100) :access :ro
  :read (logand (logior (aref *lic-isr* i) (aref *lic-fir* i)) (aref *lic-cop-ier* i) (aref *lic-cop-iep-class* i))
  :write ((lic-sync-idx i)))
(defdevreg t210-lic isr (#x10 :count 6 :stride #x100) :access :ro :read (logior (aref *lic-isr* i) (aref *lic-fir* i))
  :write ((lic-sync-idx i)))
(defdevreg t210-lic fir (#x14 :count 6 :stride #x100) :access :ro :read (aref *lic-fir* i) :write ((lic-sync-idx i)))
(defdevreg t210-lic fir-set (#x18 :count 6 :stride #x100) :access :ro :read 0
  :write ((setf (aref *lic-fir* i) (logior (aref *lic-fir* i) v)) (lic-sync-idx i)))
(defdevreg t210-lic fir-clr (#x1C :count 6 :stride #x100) :access :ro :read 0
  :write ((setf (aref *lic-fir* i) (logand (aref *lic-fir* i) (wrap 32 (lognot v)))) (lic-sync-idx i)))
(defdevreg t210-lic cpu-ier (#x20 :count 6 :stride #x100) :access :ro :read (aref *lic-cpu-ier* i)
  :write ((lic-sync-idx i)))
(defdevreg t210-lic cpu-ier-set (#x24 :count 6 :stride #x100) :access :ro :read 0
  :write ((setf (aref *lic-cpu-ier* i) (logior (aref *lic-cpu-ier* i) v)) (lic-sync-idx i)))
(defdevreg t210-lic cpu-ier-clr (#x28 :count 6 :stride #x100) :access :ro :read 0
  :write ((setf (aref *lic-cpu-ier* i) (logand (aref *lic-cpu-ier* i) (wrap 32 (lognot v)))) (lic-sync-idx i)))
(defdevreg t210-lic cpu-iep-class (#x2C :count 6 :stride #x100) :place (aref *lic-iep-class* i)
  :write ((lic-sync-idx i)))
(defdevreg t210-lic cop-ier (#x30 :count 6 :stride #x100) :access :ro :read (aref *lic-cop-ier* i)
  :write ((lic-sync-idx i)))
(defdevreg t210-lic cop-ier-set (#x34 :count 6 :stride #x100) :access :ro :read 0
  :write ((setf (aref *lic-cop-ier* i) (logior (aref *lic-cop-ier* i) v)) (lic-sync-idx i)))
(defdevreg t210-lic cop-ier-clr (#x38 :count 6 :stride #x100) :access :ro :read 0
  :write ((setf (aref *lic-cop-ier* i) (logand (aref *lic-cop-ier* i) (wrap 32 (lognot v)))) (lic-sync-idx i)))
(defdevreg t210-lic cop-iep-class (#x3C :count 6 :stride #x100) :place (aref *lic-cop-iep-class* i)
  :write ((lic-sync-idx i)))
(define-device-access t210-lic :read lic-read :write lic-write)

(defun tmr-irq-num (i)
  "T210 TMR index 0..9 (TMR1..TMR9, TMR0) -> LIC IRQ / GIC SPI number (UNVERIFIED live boot)"
  (declare (type u32 i))
  (cond ((= i 0) 0)
        ((= i 1) 1)
        ((= i 2) 41)
        ((= i 3) 42)
        ((= i 4) 121)
        ((= i 5) 122)
        ((= i 6) 123)
        ((= i 7) 124)
        ((= i 8) 125)
        (t 156)))

(defun soc-sync-tmr-irqs ()
  "reflect *tmr-irq* bits 0..9 into T210 LIC/ICTLR and GIC SPIs (UNVERIFIED live boot)"
  (let ((v *tmr-irq*))
    (declare (type u32 v))
    (unless (= v *soc-tmr-lines*)
      (dotimes (i 10)
        (let ((l (ldb (byte 1 i) v)))
          (declare (type u32 l))
          (unless (= l (ldb (byte 1 i) *soc-tmr-lines*))
            (let ((irq (tmr-irq-num i)))
              (declare (type u32 irq))
              (lic-set-irq irq l)
              (gic-spi *gic* (+ 32 irq) l)))))
      (setq *soc-tmr-lines* v)))
  nil)

(declaim (type u32 *soc-mc-line* *soc-emc-line*))
(defparameter *soc-mc-line* 0)
(defparameter *soc-emc-line* 0)

(defun soc-dma-lines ()
  "reflect APB DMA channel interrupts (SPI 104..135) to both GIC and T210 LIC/ICTLR (UNVERIFIED live boot)"
  (let ((v (dev-irq *apbdma*)))
    (unless (= v *soc-dma-lines*)
      (dotimes (ch 32)
        (let ((l (ldb (byte 1 ch) v)))
          (declare (type u32 l))
          (unless (= l (ldb (byte 1 ch) *soc-dma-lines*))
            (lic-set-irq (+ 104 ch) l)
            (gic-spi *gic* (+ 32 104 ch) l))))
      (setq *soc-dma-lines* v))
    nil))

(define-soc-lines ((g (dev-irq *gpio*)))
  (14 (dev-irq *sdmmc1*)) (15 (dev-irq *sdmmc2*)) (19 (dev-irq *sdmmc3*)) (31 (dev-irq *sdmmc4*))
  (58 (dev-irq *se*)) (73 (dev-irq *dc*))
  (32 (logand g 1)) (33 (logand g 2)) (34 (logand g 4)) (35 (logand g 8))
  (55 (logand g 16)) (87 (logand g 32)) (89 (logand g 64)) (125 (logand g 128))
  (38 (dev-irq *i2c1*)) (84 (dev-irq *i2c2*)) (92 (dev-irq *i2c3*))
  (120 (dev-irq *i2c4*)) (53 (dev-irq *i2c5*)) (63 (dev-irq *i2c6*))
  (59 (dev-irq *spi1*)) (82 (dev-irq *spi2*)) (83 (dev-irq *spi3*)) (93 (dev-irq *spi4*))
  (36 (dev-irq *uarta*)) (37 (dev-irq *uartb*)) (46 (dev-irq *uartc*)) (90 (dev-irq *uartd*)))

(declaim (inline soc-host1x-level soc-emc-level))
(defun soc-host1x-level () (if (/= (dev-irq *host1x*) 0) 1 0))
(defun soc-emc-level () (if (/= (logior (dev-irq *emc0*) (dev-irq *emc1*)) 0) 1 0))

(defun soc-irqs-pending-p ()
  "a device's level, by a register's write or the display's frame, is not told to the GIC and the LIC yet: the next
   SOC-ADVANCE tells it (SOC-IRQS), so no more than a microsecond may pass in it"
  (or (/= (soc-lines-now) *soc-lines*)
      (/= (soc-host1x-level) *soc-host1x-irq*)
      (/= (dev-irq *apbdma*) *soc-dma-lines*)
      (/= *tmr-irq* *soc-tmr-lines*)
      (/= (dev-irq *mc*) *soc-mc-line*)
      (/= (soc-emc-level) *soc-emc-line*)
      (/= (soc-pd-alert-now) *soc-pd-alert*)))

(defun soc-irqs ()
  (soc-pd-alert)
  (soc-lines-sync)
  (let ((l (soc-host1x-level)))
    (declare (type u32 l))
    (unless (= l *soc-host1x-irq*)
      (setq *soc-host1x-irq* l)
      (gic-spi *gic* (+ 32 65) l)))
  (soc-dma-lines)
  (soc-sync-tmr-irqs)
  (rtc-check-alarm)
  ;; MC (T210 SPI 77 = GIC IRQ 109, LIC bank 2 bit 13) and EMC0/EMC1 (SPI 78 = IRQ 110, LIC bank 2 bit 14; UNVERIFIED)
  (let ((mc (dev-irq *mc*)))
    (declare (type u32 mc))
    (unless (= mc *soc-mc-line*)
      (setq *soc-mc-line* mc)
      (lic-set-irq 77 mc)
      (gic-spi *gic* (+ 32 77) mc)))
  (let ((emc (soc-emc-level)))
    (declare (type u32 emc))
    (unless (= emc *soc-emc-line*)
      (setq *soc-emc-line* emc)
      (lic-set-irq 78 emc)
      (gic-spi *gic* (+ 32 78) emc)))
  nil)

(defun soc-dc-frame (dc)
  "advance one display controller by one frame: drain queued syncpts and fire CONT_SYNCPT_VSYNC"
  (declare (type tegra-dc dc))
  (tdc-frame dc)
  ;; the GENERAL increments that wait for this frame's end or the next one's start (FRAME_DONE, FRAME_START)
  (when (/= (ldb (byte 2 5) (dev-reg dc (* 4 #x32))) 0)
    (dotimes (k (tdc-spt-n dc)) (th1x-incr *host1x* (tdc-frame-syncpt dc k)))
    (tdc-frame-syncpt-done dc))
  ;; the frame's sync point: DC_CMD_CONT_SYNCPT_VSYNC (28h) ENABLE (8), its index (7:0), while the display runs
  (let ((v (dev-reg dc (* 4 #x28))))
    (when (and (logbitp 8 v) (/= (ldb (byte 2 5) (dev-reg dc (* 4 #x32))) 0))
      (th1x-incr *host1x* (ldb (byte 8 0) v))))
  nil)

(defun soc-uart-active-p (u)
  (declare (type tegra-uart u))
  (not (tuart-idle-p u)))

(defun soc-next-event-us (max-us)
  "how many microseconds up to MAX-US can pass in one SOC-ADVANCE without firing any TMR/WDT expiry,
   RTC alarm, BT inquiry completion, UART/APBDMA serial work, or crossing more than one display frame;
   0 while a device's interrupt line waits to be told"
  (declare (type u64 max-us))
  (let ((k max-us))
    (declare (type u64 k))
    (when (or (= k 0) (<= *soc-next-frame* *soc-us*)) (return-from soc-next-event-us 0))
    (let ((to-frame (- *soc-next-frame* *soc-us*)))
      (declare (type u64 to-frame))
      (when (< to-frame k) (setq k to-frame)))
    ;; Serial/APBDMA: any active UART or APBDMA channel needs per-us ticks
    (when (or (/= (tapb-active *apbdma*) 0)
              (soc-uart-active-p *uarta*) (soc-uart-active-p *uartb*)
              (soc-uart-active-p *uartc*) (soc-uart-active-p *uartd*)
              (soc-uart-active-p *uarte*))
      (return-from soc-next-event-us 0))
    (when (and (= (bt-held *bt*) 0) (> (bt-inq-left *bt*) 0))
      (let ((rem (- (bt-inq-left *bt*) 1)))
        (declare (type u64 rem))
        (when (= rem 0) (return-from soc-next-event-us 0))
        (when (< rem k) (setq k rem))))
    ;; Enabled TMR0..9: expires when step > cnt, so advancing at most cnt us fires nothing
    (dotimes (i 10)
      (when (logbitp 31 (aref *tmr-ptv* i))
        (let ((cnt (aref *tmr-cnt* i)))
          (declare (type u32 cnt))
          (when (= cnt 0) (return-from soc-next-event-us 0))
          (when (< cnt k) (setq k cnt)))))
    ;; Armed RTC alarms: stop 1 us before the matching ms or sec boundary
    (when (/= *rtc-armed* 0)
      (when (and (/= (logand *rtc-armed* 4) 0) (/= *rtc-ms-alarm0* 0))
        (let ((ms (wrap 32 (floor *soc-us* 1000))))
          (declare (type u32 ms))
          (when (>= ms *rtc-ms-alarm0*) (return-from soc-next-event-us 0))
          (let ((rem (- (* (the u64 (- *rtc-ms-alarm0* ms)) 1000) (mod *soc-us* 1000) 1)))
            (declare (type u64 rem))
            (when (= rem 0) (return-from soc-next-event-us 0))
            (when (< rem k) (setq k rem)))))
      (when (and (/= (logand *rtc-armed* 1) 0) (/= *rtc-sec-alarm0* 0))
        (let ((sec (rtc-seconds)))
          (declare (type u32 sec))
          (when (>= sec *rtc-sec-alarm0*) (return-from soc-next-event-us 0))
          (let ((rem (- (* (the u64 (- *rtc-sec-alarm0* sec)) 1000000) (mod *soc-us* 1000000) 1)))
            (declare (type u64 rem))
            (when (= rem 0) (return-from soc-next-event-us 0))
            (when (< rem k) (setq k rem)))))
      (when (and (/= (logand *rtc-armed* 2) 0) (/= *rtc-alarm1* 0))
        (let ((sec (rtc-seconds)))
          (declare (type u32 sec))
          (when (>= sec *rtc-alarm1*) (return-from soc-next-event-us 0))
          (let ((rem (- (* (the u64 (- *rtc-alarm1* sec)) 1000000) (mod *soc-us* 1000000) 1)))
            (declare (type u64 rem))
            (when (= rem 0) (return-from soc-next-event-us 0))
            (when (< rem k) (setq k rem))))))
    (if (soc-irqs-pending-p) 0 k)))

(defun soc-advance (us)
  "US microseconds pass: the display's frames that end in them; the devices' lines to the GIC"
  (declare (type u64 us))
  (soc-serial-tick us)
  (tmr-tick us)
  (soc-irqs)
  (setq *soc-us* (+ *soc-us* us))
  (soc-ctr-sync)
  (rtc-check-alarm)
  (loop while (>= *soc-us* *soc-next-frame*) do
    (soc-dc-frame *dc*)
    (soc-dc-frame *dcb*)
    (setq *soc-next-frame* (+ *soc-next-frame* +frame-us+)))
  nil)

;;; ---- the small blocks ------------------------------------------------------------------------

(defun car-pll-base (off)
  (declare (type u32 off))
  (let ((v (dev-reg *car* off)))
    (if (logbitp 30 v) (logior v (ash 1 27)) v)))

(defun car-plle-misc ()
  (let ((v (dev-reg *car* #xEC)))
    (if (logtest (dev-reg *car* #xE8) #xC0000000) (logior v (ash 1 11)) v)))

(defun car-osc-freq-det (v mask)
  "OSC_FREQ_DET (058h): a trigger (31) counts the oscillator's cycles into OSC_FREQ_DET_STATUS (05Ch) at once"
  (declare (type u32 v mask))
  (let ((w (dev-merge (dev-reg *car* #x058) v mask)))
    (if (logbitp 31 w)
        (let ((win (logand w #xF)))
          (setf (dev-reg *car* #x05C) (logand (ash (* 38400000 (+ win 1)) -15) #xFFFF)
                (dev-reg *car* #x058) (logand w #x7FFFFFFF)))
        (setf (dev-reg *car* #x058) w)))
  nil)

(defun car-release-cpus (bits)
  (declare (type u32 bits))
  (let ((was (logior (soc-cpu-running 0) (ash (soc-cpu-running 1) 1) (ash (soc-cpu-running 2) 2)
                     (ash (soc-cpu-running 3) 3))))
    (setq *cpug-rst* (logand *cpug-rst* (wrap 32 (lognot bits))))
    (dotimes (n 4)
      (when (and (= (soc-cpu-running n) 1) (not (logbitp n was)))
        (say 1 "nx soc: CCPLEX core " (udec n) " out of reset at " (hex (soc-cpu-reset-vector) 10)))))
  nil)

(defdevice t210-car :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *car* off)
  :rest-write ((dev-store *car* off v mask)))
;; RST_DEVICES_x and CLK_OUT_ENB_x by their SET and CLR registers, which read as the register that they act on
(defdevreg t210-car set-004 (#x300 :count 3 :stride #x8) :access :ro :read (dev-reg *car* (+ #x004 (* #x4 i)))
  :write ((dev-set-bits *car* (+ #x004 (* #x4 i)) v)))
(defdevreg t210-car clr-004 (#x304 :count 3 :stride #x8) :access :ro :read (dev-reg *car* (+ #x004 (* #x4 i)))
  :write ((dev-clear-bits *car* (+ #x004 (* #x4 i)) v)))
(defdevreg t210-car set-010 (#x320 :count 3 :stride #x8) :access :ro :read (dev-reg *car* (+ #x010 (* #x4 i)))
  :write ((dev-set-bits *car* (+ #x010 (* #x4 i)) v)))
(defdevreg t210-car clr-010 (#x324 :count 3 :stride #x8) :access :ro :read (dev-reg *car* (+ #x010 (* #x4 i)))
  :write ((dev-clear-bits *car* (+ #x010 (* #x4 i)) v)))
(defdevreg t210-car set-358 (#x430 :count 4 :stride #x8) :access :ro :read (dev-reg *car* (+ #x358 (* #x4 i)))
  :write ((dev-set-bits *car* (+ #x358 (* #x4 i)) v)))
(defdevreg t210-car clr-358 (#x434 :count 4 :stride #x8) :access :ro :read (dev-reg *car* (+ #x358 (* #x4 i)))
  :write ((dev-clear-bits *car* (+ #x358 (* #x4 i)) v)))
(defdevreg t210-car set-04c #x470 :access :ro :read (dev-reg *car* #x04C)
  :write ((dev-set-bits *car* #x04C v)))
(defdevreg t210-car clr-04c #x474 :access :ro :read (dev-reg *car* #x04C)
  :write ((dev-clear-bits *car* #x04C v)))
(defdevreg t210-car set-280 (#x284 :count 4 :stride #xC) :access :ro :read (dev-reg *car* (+ #x280 (* #xC i)))
  :write ((dev-set-bits *car* (+ #x280 (* #xC i)) v)))
(defdevreg t210-car clr-280 (#x288 :count 4 :stride #xC) :access :ro :read (dev-reg *car* (+ #x280 (* #xC i)))
  :write ((dev-clear-bits *car* (+ #x280 (* #xC i)) v)))
;; PLL BASE: LOCK (27) while ENABLE (30) is set
(defdevreg t210-car pll-base (#x80 :count 7 :stride #x10) :access :ro :read (car-pll-base off)
  :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-e8 #xE8 :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-4b8 #x4B8 :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-4e8 #x4E8 :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-4fc #x4FC :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-590 #x590 :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-5a4 #x5A4 :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-5e8 #x5E8 :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
(defdevreg t210-car pll-base-67c #x67C :access :ro :read (car-pll-base off) :write ((dev-store *car* off v mask)))
;; PLLE_MISC: PLLE_LOCK (11) while PLLE_BASE (E8h) is enabled ([T210TRM] 5.2.35)
(defdevreg t210-car plle-misc #xEC :access :ro :read (car-plle-misc) :write ((dev-store *car* off v mask)))
(defdevreg t210-car osc-freq-det #x058 :access :ro :read (dev-reg *car* #x058) :write ((car-osc-freq-det v mask)))
(defdevreg t210-car osc-freq-det-status #x05C :access :ro :read (dev-reg *car* #x05C))
;; RST_CPUG_CMPLX_SET (340h, 450h) and _CLR (344h, 454h)
(defdevreg t210-car rst-cpug-cmplx-set (#x340 :count 2 :stride #x110) :access :ro :read *cpug-rst*
  :write ((setq *cpug-rst* (logior *cpug-rst* v))))
(defdevreg t210-car rst-cpug-cmplx-clr (#x344 :count 2 :stride #x110) :access :ro :read *cpug-rst*
  :write ((car-release-cpus v)))
(define-device-access t210-car :read car-read :write car-write)

;;; ---- the CCPLEX's blocks ------------------------------------------------------------------------

;; The PMC's scratch registers and their locks ([HEKATE] pmc_t210.h, [AMS] tegra_pmc.hpp: the offsets; [AMS]
;; libexosphere pmc_api.cpp, DisableRegisterIndex: the locks). SECURE_SCRATCHn has two sticky bits, no more writes and
;; one above it no more reads: n 0 to 7 in SEC_DISABLE (004h) from bit 4, n 8 to 119 sixteen to a register in
;; SEC_DISABLE2 to 8. The plain SCRATCH registers have none. SEC_DISABLE's bits 0 to 3 and 23 to 31 lock what is not known here.
(defun pmc-secure-scratch-idx (off)
  "n of SECURE_SCRATCHn at PMC offset OFF, 0 to 119, or 255"
  (declare (type u32 off))
  (cond ((/= (logand off 3) 0) 255)
        ((and (>= off #xB0) (<= off #xC4)) (ash (- off #xB0) -2))
        ((and (>= off #x224) (<= off #x228)) (+ 6 (ash (- off #x224) -2)))
        ((and (>= off #x300) (<= off #x41C)) (+ 8 (ash (- off #x300) -2)))
        ((and (>= off #xA98) (<= off #xB34)) (+ 80 (ash (- off #xA98) -2)))
        (t 255)))

(defun pmc-sec-disable-reg (idx)
  "the offset of the SEC_DISABLE register that holds SECURE_SCRATCH IDX's lock bits"
  (declare (type u32 idx))
  (if (< idx 8)
      #x004
      (case (ash (- idx 8) -4) (0 #x2C4) (1 #x2D8) (2 #x5B0) (3 #x5B4) (4 #x5B8) (5 #x5BC) (t #x5C0))))

(defun pmc-scratch-lock-bit (off read)
  "1 if the secure scratch register at OFF is locked against writes (READ 0) or reads (READ 1)"
  (declare (type u32 off read))
  (let ((idx (pmc-secure-scratch-idx off)))
    (declare (type u32 idx))
    (if (= idx 255)
        0
        (ldb (byte 1 (+ read (if (< idx 8) (+ 4 (* 2 idx)) (* 2 (logand (- idx 8) 15)))))
             (dev-reg *pmc* (pmc-sec-disable-reg idx))))))

(defun pmc-scratch-locked-p (off) (declare (type u32 off)) (= (pmc-scratch-lock-bit off 0) 1))
(defun pmc-scratch-read-locked-p (off) (declare (type u32 off)) (= (pmc-scratch-lock-bit off 1) 1))

(defun pmc-reboot-preserve-p (off)
  "true if the register at PMC offset OFF is a scratch register, which a reset of the machine keeps: SCRATCH0-23, 24-42,
   43-55, 56-299 and the secure ones ([HEKATE] pmc_t210.h, [AMS] tegra_pmc.hpp)"
  (declare (type u32 off))
  (or (and (>= off #x50) (<= off #xAC)) (and (>= off #xFC) (<= off #x144)) (and (>= off #x22C) (<= off #x25C))
      (and (>= off #x600) (<= off #x9CC)) (/= (pmc-secure-scratch-idx off) 255)))

(defun soc-pmc-reboot ()
  "perform a T210 PMC main/watchdog reset: reset SoC peripherals while preserving
   PMC_SCRATCH* / PMC_SECURE_SCRATCH*, loaded fuses, and loaded iROM, set PMC_RST_STATUS (1B4h)
   from *SOC-PMC-RESET-SRC* (defaulting to 3 SW_MAIN; 1 WATCHDOG), and clear reset latches
   (UNVERIFIED live boot)"
  (let ((src (if (= *soc-pmc-reset-src* 0) 3 *soc-pmc-reset-src*)))
    (declare (type u32 src))
    (dotimes (i 768)
      (let ((off (ash i 2)))
        (setf (aref *pmc-reboot-save* i)
              (if (pmc-reboot-preserve-p off) (dev-reg *pmc* off) 0))))
    (dotimes (i +dev-words+)
      (setf (aref *fuse-reboot-save* i) (aref (dev-regs *fuse*) i)))
    (soc-reset-core)
    (dotimes (i +dev-words+)
      (setf (aref (dev-regs *fuse*) i) (aref *fuse-reboot-save* i)))
    (setf (dev-reg *fuse* #x000) #x00040000)
    (dotimes (i 768)
      (let ((off (ash i 2)))
        (when (pmc-reboot-preserve-p off)
          (setf (dev-reg *pmc* off) (aref *pmc-reboot-save* i)))))
    (setf (dev-reg *pmc* #x1B4) src)
    (setq *soc-pmc-reset-req* 0
          *soc-pmc-reset-src* 0)
    nil))

(defdevice t210-misc :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *misc* off)
  :rest-write ((dev-store *misc* off v mask)))
;; PP_STRAPPING_OPT_A and GP_HIDREV: read only
(defdevreg t210-misc pp-strapping-opt-a #x008 :access :ro :read (dev-reg *misc* #x008))
(defdevreg t210-misc gp-hidrev #x804 :access :ro :read (dev-reg *misc* #x804))
(define-device-access t210-misc :read misc-read :write misc-write)

(defun pinmux-write (off v mask)
  "PINMUX_AUX write: LOCK (bit 7) is sticky-1; writes are ignored once locked until reset."
  (declare (type u32 off v mask))
  (unless (logbitp 7 (dev-reg *pinmux* off))
    (dev-store *pinmux* off v mask))
  nil)

(defun pmc-pwrgate-toggle ()
  "PWRGATE_TOGGLE with START (8): the partition PARTID (4:0) turns on or off in PWRGATE_STATUS at once"
  (let* ((partid (ldb (byte 5 0) (dev-reg *pmc* #x30)))
         (b (ash 1 partid))
         (next (logxor (dev-reg *pmc* #x38) b)))
    (declare (type u32 partid b next))
    (setf (dev-reg *pmc* #x38) next)
    (when (= (logand next b) 0)
      (dev-set-bits *pmc* #x2C b))
    (dev-clear-bits *pmc* #x30 #x100))
  nil)

(defun pmc-dpd-req (off)
  (declare (type u32 off))
  (let* ((req (dev-reg *pmc* off))
         (code (ash req -30))
         (pads (logand req #x3FFFFFFF))
         (st (if (= off #x1B8) #x1BC #x1C4)))
    (declare (type u32 req code pads st))
    (cond ((= code 1) (dev-clear-bits *pmc* st pads))
          ((= code 2) (dev-set-bits *pmc* st pads)))
    (setf (dev-reg *pmc* off) pads))
  nil)

;; the offsets that are not listed: the scratch registers among them answer to their locks
(defdevice t210-pmc :size #x1000 :width 32 :lanes t :aligned t
  :rest (if (pmc-scratch-read-locked-p off) 0 (dev-read *pmc* off))
  :rest-write ((unless (pmc-scratch-locked-p off) (dev-store *pmc* off v mask))))
(defdevreg t210-pmc cntrl #x00 :place (dev-reg *pmc* #x00)
  :write ((when (logbitp 4 (dev-reg *pmc* #x00))
            (setq *soc-pmc-reset-req* 1
                  *soc-pmc-reset-src* 3)
            (soc-halt-bump))))
;; SEC_DISABLE, SEC_DISABLE2 to 8: a bit set stays set until the reset
(defdevreg t210-pmc sec-disable #x004 :place (dev-reg *pmc* #x004) :fields ((locks 0 32 :w1s)))
(defdevreg t210-pmc sec-disable2 #x2C4 :place (dev-reg *pmc* #x2C4) :fields ((locks 0 32 :w1s)))
(defdevreg t210-pmc sec-disable3 #x2D8 :place (dev-reg *pmc* #x2D8) :fields ((locks 0 32 :w1s)))
(defdevreg t210-pmc sec-disable4-8 (#x5B0 :count 5) :place (dev-reg *pmc* (+ #x5B0 (* 4 i))) :fields ((locks 0 32 :w1s)))
(defdevreg t210-pmc clamp-status #x2C :access :ro :read (dev-reg *pmc* #x2C))
(defdevreg t210-pmc pwrgate-toggle #x30 :place (dev-reg *pmc* #x30) :read (logand (dev-reg *pmc* #x30) (lognot #x100))
  :write ((when (logbitp 8 (dev-reg *pmc* #x30)) (pmc-pwrgate-toggle))))
(defdevreg t210-pmc remove-clamping #x34 :place (dev-reg *pmc* #x34) :read (logand (dev-reg *pmc* #x34) (lognot #x100))
  :write ((dev-clear-bits *pmc* #x2C (dev-reg *pmc* #x34))
          (setf (dev-reg *pmc* #x34) 0)))
(defdevreg t210-pmc pwrgate-status #x38 :access :ro :read (dev-reg *pmc* #x38))
;; IO_DPD_REQ, IO_DPD2_REQ and their STATUS registers
(defdevreg t210-pmc io-dpd-req (#x1B8 :count 2 :stride 8) :place (dev-reg *pmc* (+ #x1B8 (* 8 i)))
  :write ((pmc-dpd-req (+ #x1B8 (* 8 i)))))
(defdevreg t210-pmc io-dpd-status (#x1BC :count 2 :stride 8) :access :ro :read (dev-reg *pmc* (+ #x1BC (* 8 i))))
(define-device-access t210-pmc :read pmc-read :write pmc-write)

(defun wdt-tmr-src-index (src)
  "map T210 WDT_CFG.TMR_SRC (0..15) to *tmr-ptv* index (0..9), or 10 if none (UNVERIFIED live boot)"
  (declare (type u32 src))
  (cond ((= src 0) 9)
        ((<= src 9) (- src 1))
        (t 10)))

(defun wdt-tmr-expired (tmr-idx)
  "advance enabled T210 WDT0..4 sourced from timer TMR-IDX on timer expiry (UNVERIFIED live boot)"
  (declare (type u32 tmr-idx))
  (dotimes (i 5)
    (let ((st (aref *wdt-status* i)))
      (declare (type u32 st))
      (when (logbitp 0 st)
        (let ((cfg (aref *wdt-cfg* i)))
          (declare (type u32 cfg))
          (when (= (wdt-tmr-src-index (ldb (byte 4 0) cfg)) tmr-idx)
            (let ((cnt (ldb (byte 8 4) st))
                  (exp (ldb (byte 2 12) st))
                  (flags (logand st #xC001)))
              (declare (type u32 cnt exp flags))
              (if (> cnt 1)
                  (setf (aref *wdt-status* i)
                        (logior flags (ash exp 12) (ash (- cnt 1) 4)))
                  (let* ((raw-per (ldb (byte 8 4) cfg))
                         (per (if (= raw-per 0) 1 raw-per)))
                    (declare (type u32 raw-per per))
                    (cond ((= exp 0)
                           (setq exp 1)
                           (when (logbitp 12 cfg)
                             (setq flags (logior flags (ash 1 14)))))
                          ((= exp 1)
                           (setq exp 2)
                           (when (logbitp 13 cfg)
                             (setq flags (logior flags (ash 1 15)))))
                          ((= exp 2)
                           (setq exp 3))
                          (t
                           (setq exp 3)
                           (when (or (logbitp 14 cfg) (logbitp 15 cfg))
                             (setq *soc-pmc-reset-req* 1
                                   *soc-pmc-reset-src* 1)
                             (soc-halt-bump))))
                    (setf (aref *wdt-status* i)
                          (logior flags (ash exp 12) (ash per 4)))))))))))
  nil)

(defun tmr-tick (us)
  "advance enabled TMR0..TMR9 countdowns by US microseconds (ptv + 1 period per alula/tegra_slopemu, UNVERIFIED)"
  (declare (type u64 us))
  (let ((step (if (> us #x1FFFFFFF) #x1FFFFFFF (ldb (byte 29 0) us))))
    (declare (type u32 step))
    (dotimes (i 10)
      (let ((ptv (aref *tmr-ptv* i)))
        (declare (type u32 ptv))
        (when (logbitp 31 ptv)
          (let ((cnt (aref *tmr-cnt* i))
                (reload (ldb (byte 29 0) ptv)))
            (declare (type u32 cnt reload))
            (if (>= cnt step)
                (setf (aref *tmr-cnt* i) (- cnt step))
                (progn
                  (setq *tmr-irq* (logior *tmr-irq* (ash 1 i)))
                  (if (logbitp 30 ptv)
                      (let* ((rem (- step cnt 1))
                             (period (+ reload 1))
                             (fires (min 1024 (+ 1 (floor rem period)))))
                        (declare (type u32 rem period fires))
                        (setf (aref *tmr-cnt* i) (- reload (mod rem period)))
                        (dotimes (k fires)
                          (declare (ignore k))
                          (wdt-tmr-expired i)))
                      (progn
                        (setf (aref *tmr-ptv* i) (logand ptv #x7FFFFFFF)
                              (aref *tmr-cnt* i) 0)
                        (wdt-tmr-expired i))))))))))
  (soc-sync-tmr-irqs)
  nil)

(defun tmr-pcr-read (i)
  (declare (type u32 i))
  (logior (if (logbitp i *tmr-irq*) (ash 1 30) 0) (aref *tmr-cnt* i)))

(defun tmr-pcr-write (i bits)
  "INTR_CLR (30) clears the timer's interrupt"
  (declare (type u32 i bits))
  (when (logbitp 30 bits)
    (setq *tmr-irq* (logand *tmr-irq* (wrap 32 (lognot (ash 1 i)))))
    (soc-sync-tmr-irqs))
  nil)

(defun wdt-command (idx bits)
  "START_COUNTER (0), DISABLE_COUNTER (1, after the unlock pattern)"
  (declare (type u32 idx bits))
  (when (logbitp 0 bits)
    (let* ((raw-per (ldb (byte 8 4) (aref *wdt-cfg* idx)))
           (per (if (= raw-per 0) 1 raw-per)))
      (declare (type u32 raw-per per))
      (setf (aref *wdt-status* idx) (logior 1 (ash per 4)))))
  (when (and (logbitp 1 bits) (/= (aref *wdt-unlocked* idx) 0))
    (setf (aref *wdt-status* idx) 0
          (aref *wdt-unlocked* idx) 0))
  nil)

(defdevice t210-tmr :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *tmr* off)
  :rest-write ((dev-store *tmr* off v mask)))
;; TMR1, TMR2 (0h) and TMR3 to TMR0 (50h): PTV and PCR
(defdevreg t210-tmr tmr-a-ptv (#x0 :count 2 :stride 8) :place (aref *tmr-ptv* i)
  :write ((setf (aref *tmr-cnt* i) (ldb (byte 29 0) (aref *tmr-ptv* i)))))
(defdevreg t210-tmr tmr-a-pcr (#x4 :count 2 :stride 8) :access :ro :read (tmr-pcr-read i) :write ((tmr-pcr-write i v)))
(defdevreg t210-tmr tmr-b-ptv (#x50 :count 8 :stride 8) :place (aref *tmr-ptv* (+ 2 i))
  :write ((setf (aref *tmr-cnt* (+ 2 i)) (ldb (byte 29 0) (aref *tmr-ptv* (+ 2 i))))))
(defdevreg t210-tmr tmr-b-pcr (#x54 :count 8 :stride 8) :access :ro :read (tmr-pcr-read (+ 2 i))
  :write ((tmr-pcr-write (+ 2 i) v)))
(defdevreg t210-tmr timerus-cntr-1us #x10 :access :ro :read (wrap 32 *soc-us*))
(defdevreg t210-tmr shared-intr-status #x1A0 :access :ro :read *tmr-irq*)
;; WDT0 to WDT4 (100h, stride 20h): CONFIG, STATUS, COMMAND, UNLOCK_PATTERN (UNVERIFIED live boot)
(defdevreg t210-tmr wdt-config (#x100 :count 5 :stride #x20) :place (aref *wdt-cfg* i))
(defdevreg t210-tmr wdt-status (#x104 :count 5 :stride #x20) :access :ro :read (aref *wdt-status* i))
(defdevreg t210-tmr wdt-command (#x108 :count 5 :stride #x20) :access :ro :read 0 :write ((wdt-command i v)))
(defdevreg t210-tmr wdt-unlock-pattern (#x10C :count 5 :stride #x20) :access :ro :read 0
  :write ((setf (aref *wdt-unlocked* i) (if (= v #xC45A) 1 0))))
(define-device-access t210-tmr :read tmr-read :write tmr-write)

(defdevice t210-evp :size #x400 :width 32 :lanes t :aligned t)
(defdevreg t210-evp vector (0 :count 256) :place (aref *evp-regs* i))
(define-device-access t210-evp :read evp-read :write evp-write)

(defun evp-cop-vector (kind)
  "read T210 EVP_COP_*_VECTOR (kind 0..7 -> 6000_F200h + kind*4, UNVERIFIED live boot)"
  (declare (type u32 kind))
  (aref *evp-regs* (+ #x80 (logand kind 7))))

(defun flow-cop-halted-p ()
  "1 when FLOW_CTLR_HALT_COP_EVENTS mode bits (31:29) hold the BPMP halted, else 0"
  *flow-cop-halted*)

(defun flow-cop-wake ()
  "clear FLOW_CTLR COP halt latch when an event or IRQ wakes the BPMP"
  (setq *flow-cop-halted* 0)
  (soc-halt-bump)
  nil)

(defun flow-cpu-halt-off (n)
  "byte offset of FLOW_CTLR_HALT_CPU<N>_EVENTS (00h, 14h, 1Ch, 24h)"
  (declare (type u32 n))
  (if (= n 0) #x00 (+ #x0C (* n 8))))

(defun flow-cpu-csr-off (n)
  "byte offset of FLOW_CTLR_CPU<N>_CSR (08h, 18h, 20h, 28h)"
  (declare (type u32 n))
  (if (= n 0) #x08 (+ #x10 (* n 8))))

(defun flow-cpu-halted-p (n)
  "1 when FLOW_CTLR holds CCPLEX core N halted, else 0"
  (declare (type u32 n))
  (ldb (byte 1 n) *flow-cpu-halted*))

(defun flow-halt-events (n off)
  "HALT_CPU<n>_EVENTS at OFF holds core N halted while its mode (31:29) is not 0"
  (declare (type u32 n off))
  (let ((mode (ash (dev-reg *flow* off) -29))
        (bit (ash 1 n)))
    (if (= mode 0)
        (setq *flow-cpu-halted* (logand *flow-cpu-halted* (lognot bit)))
        (setq *flow-cpu-halted* (logior *flow-cpu-halted* bit))))
  nil)

;; read a T210 FLOW_CTLR register at byte offset OFF within 6000_7000h-6000_7FFFh
(defdevice t210-flow :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *flow* off)
  :rest-write ((dev-store *flow* off v mask)))
;; CPU<n>_CSR: EVENT_FLAG (14) and INTR_FLAG (15) are W1C
(defdevreg t210-flow cpu0-csr #x08 :place (dev-reg *flow* #x08)
  :fields ((low 0 14) (event-flag 14 1 :w1c) (intr-flag 15 1 :w1c) (high 16 16)))
(defdevreg t210-flow cpu-csr (#x18 :count 3 :stride 8) :place (dev-reg *flow* (+ #x18 (* 8 i)))
  :fields ((low 0 14) (event-flag 14 1 :w1c) (intr-flag 15 1 :w1c) (high 16 16)))
(defdevreg t210-flow halt-cpu0-events #x00 :place (dev-reg *flow* #x00) :write ((flow-halt-events 0 #x00)))
(defdevreg t210-flow halt-cpu-events (#x14 :count 3 :stride 8) :place (dev-reg *flow* (+ #x14 (* 8 i)))
  :write ((flow-halt-events (+ 1 i) (+ #x14 (* 8 i)))))
(defdevreg t210-flow halt-cop-events #x04 :place (dev-reg *flow* #x04)
  :write ((let ((nv (dev-reg *flow* #x04)))
            (setq *flow-cop-halt-reg* nv
                  *flow-cop-halted* (if (/= (ash nv -29) 0) 1 0))
            (soc-halt-bump))))
;; RAM_REPAIR: REQ (0) is done at once, STS (1) set
(defdevreg t210-flow ram-repair #x40 :place (dev-reg *flow* #x40)
  :write ((when (logbitp 0 (dev-reg *flow* #x40)) (dev-set-bits *flow* #x40 2))))
(define-device-access t210-flow :read flow-read :write flow-write)

(defun flow-cpu-sync (n irq fiq event wait-state)
  "sync FLOW_CTLR halt/powergate state for core N (0-3) with pending IRQ/FIQ/EVENT/WAIT-STATE;
   returns 1 if core N just woke from powergate, else 0"
  (declare (type u32 n irq fiq event wait-state))
  (let* ((bit (ash 1 n))
         (halted (logbitp n *flow-cpu-halted*))
         (pwrgated (logbitp n *flow-cpu-pwrgated*)))
    (if (and (not halted) (not pwrgated)
             (or (= wait-state 0)
                 (let ((csr (dev-reg *flow* (flow-cpu-csr-off n))))
                   (or (not (logbitp 0 csr))
                       (let ((wfi-bmp (ldb (byte 4 8) csr)))
                         (and (/= wfi-bmp 0) (not (logbitp n wfi-bmp))))))))
        0
        (let* ((halt-off (flow-cpu-halt-off n))
               (csr-off (flow-cpu-csr-off n))
               (ce (case n (0 14) (1 9) (2 10) (t 11)))
               (csr (dev-reg *flow* csr-off))
               (woken 0))
          ;; WFI/WFE powergate entry when CPU<n>_CSR.ENABLE (bit 0) is set
          (when (and (/= wait-state 0)
                     (not (logbitp n *flow-cpu-pwrgated*))
                     (logbitp 0 csr)
                     (let ((wfi-bmp (ldb (byte 4 8) csr)))
                       (or (= wfi-bmp 0) (logbitp n wfi-bmp))))
            (setq *flow-cpu-pwrgated* (logior *flow-cpu-pwrgated* bit)
                  *flow-cpu-halted* (logior *flow-cpu-halted* bit)
                  *soc-touch-gen* (wrap 64 (+ *soc-touch-gen* 1)))
            (dev-clear-bits *pmc* #x38 (ash 1 ce)))
          ;; Wakeup when halted or powergated
          (when (or (logbitp n *flow-cpu-halted*) (logbitp n *flow-cpu-pwrgated*))
            (let* ((halt-reg (dev-reg *flow* halt-off))
                   (mode (ash halt-reg -29))
                   (pwrgated (logbitp n *flow-cpu-pwrgated*))
                   (irq-wake (and (/= irq 0)
                                  (or (logbitp 10 halt-reg) (= mode 4) (= mode 5) (= mode 6) pwrgated)))
                   (fiq-wake (and (/= fiq 0)
                                  (or (logbitp 11 halt-reg) (= mode 4) (= mode 5) (= mode 6) pwrgated)))
                   (evt-wake (and (/= event 0)
                                  (or (logbitp 1 csr) (= mode 2) (= mode 3) (= mode 6)))))
              (when (or irq-wake fiq-wake evt-wake)
                (when (or irq-wake fiq-wake)
                  (dev-set-bits *flow* csr-off #x8000))
                (when evt-wake
                  (dev-set-bits *flow* csr-off #x4000))
                (setq *flow-cpu-halted* (logand *flow-cpu-halted* (lognot bit)))
                (when (/= mode 0)
                  (dev-clear-bits *flow* halt-off #xE0000000))
                (when pwrgated
                  (dev-set-bits *pmc* #x38 (ash 1 ce))
                  (setq *flow-cpu-pwrgated* (logand *flow-cpu-pwrgated* (lognot bit))
                        woken 1))
                (setq *soc-touch-gen* (wrap 64 (+ *soc-touch-gen* 1))))))
          woken))))

;; The UARTs (dev/soc/tegra/uart.lisp) and what is on their lines: the debug consoles, said a line at a time, and
;; the Bluetooth controller, answered at each access and each tick.
(defmacro soc-console (con u)
  `(when (> (serial-dev-n (tuart-link ,u)) 0)
     (loop while (= (serial-console-take ,con (tuart-link ,u)) 1) do
       (say 0 "nx uart: " (text (scon-line ,con) (scon-len ,con)))
       (serial-console-clear ,con))))

(defun soc-serial ()
  "the lines moved: each UART's bytes to its device, the devices' answers back"
  (when (> (serial-dev-n (tuart-link *uartd*)) 0)
    (bt-service *bt* (tuart-link *uartd*))
    (tuart-pump *uartd*))
  (soc-console *cona* *uarta*)
  (soc-console *conb* *uartb*)
  (soc-console *conc* *uartc*)
  (soc-console *cone* *uarte*)
  nil)

(defun soc-serial-tick (us)
  (declare (type u64 us))
  (bt-tick *bt* (tuart-link *uartd*) us)
  (tuart-tick *uarta* us) (tuart-tick *uartb* us) (tuart-tick *uartc* us) (tuart-tick *uartd* us)
  (tuart-tick *uarte* us)
  (soc-serial)
  (soc-apbdma-run)
  nil)

;; The APB DMA's requests (CSR's REQ_SEL, [T210TRM] 21.2.6.1): the UARTs' A 8, B 9, C 10, D 19 (uart.lisp's
;; TUART-TX-DREQ and TUART-RX-DREQ); no other device's request is modelled: a channel that waits on one never
;; moves (said once)
(defmacro soc-dreq-uart (u to-dev) `(if ,to-dev (tuart-tx-dreq ,u) (tuart-rx-dreq ,u)))

(defun soc-apbdma-dreq (req to-dev)
  (declare (type u32 req))
  (cond ((= req 8) (soc-dreq-uart *uarta* to-dev))
        ((= req 9) (soc-dreq-uart *uartb* to-dev))
        ((= req 10) (soc-dreq-uart *uartc* to-dev))
        ((= req 19) (soc-dreq-uart *uartd* to-dev))
        (t (dev-refuse *apbdma* 4 "nx soc: an APB DMA request other than the UARTs' is not modelled: request "
                       (udec req) " never comes")
           nil)))

(defun soc-apbdma-run ()
  "the APB DMA's active channels move what their requests let them: memory (through the SMMU, the MC's client
   PPCS, MC_SMMU_PPCS_ASID 270h, [AMS] tegra_mc.hpp) to the APB register, or back; then the lines move"
  (let ((act (tapb-active *apbdma*)))
    (unless (= act 0)
      (dotimes (ch 32)
        (when (logbitp ch act)
          (let ((to-dev (tapb-to-device-p *apbdma* ch)) (flow (tapb-flow-p *apbdma* ch))
                (req (tapb-req *apbdma* ch)) (apb (tapb-apb *apbdma* ch)) (guard 0))
            (declare (type u32 guard))
            (loop while (and (logbitp 31 (dev-reg *apbdma* (+ #x1000 (* ch #x40)))) (> (tapb-left *apbdma* ch) 0)
                             (< guard 8192) (or (not flow) (soc-apbdma-dreq req to-dev)))
                  do (let* ((n (min (tapb-unit *apbdma* ch) (tapb-left *apbdma* ch)))
                            (pa (tmc-translate-checked *mc* #x270 (tapb-ahb *apbdma* ch)
                                                       (if to-dev +tmc-dir-read+ +tmc-dir-write+))))
                       ;; UNVERIFIED: Linux's Tegra APBDMA driver has no channel fault/error state;
                       ;; on an SMMU fault drop the faulting write (read 0 for to-dev) and advance
                       ;; the transfer normally so the channel finishes and raises ISE_EOC.
                       (if to-dev
                           (let ((v 0))
                             (declare (type u32 v))
                             (unless (= pa +tmc-fault+)
                               (dotimes (i n) (setq v (logior v (ash (dev-dma-read8 (+ pa i)) (* 8 i))))))
                             (soc-write32 apb v #xFFFFFFFF))
                           (let ((v (soc-read32 apb)))
                             (unless (= pa +tmc-fault+)
                               (dotimes (i n) (dev-dma-write8 (+ pa i) (ldb (byte 8 (* 8 i)) v))))))
                       (tapb-moved *apbdma* ch n)
                       (setq guard (+ guard 1)))))))
      (soc-serial))
    nil))

(defun soc-bt-reset-line ()
  "BT_RST (PH4) as the GPIO block leaves it (port H's IN register, 13Ch): low holds the controller in reset"
  (bt-hold *bt* (tuart-link *uartd*) (if (logbitp 4 (tgpio-read *gpio* #x13C)) 0 1))
  (tuart-pump *uartd*)
  (soc-serial))

;; PWM (7000_A000h): PWM_CSR_0..3 at stride 10h
(defdevice t210-pwm :size #x100 :width 32 :lanes t :aligned t)
(defdevreg t210-pwm csr (0 :count 4 :stride #x10) :place (aref *pwm-csr* i))
(define-device-access t210-pwm :read pwm-read :write pwm-write)

(defun sb-vector-write (off v mask)
  (declare (type u32 off v mask))
  (unless (and (/= *soc-ns* 0) (logbitp 1 (dev-reg *sb* #x200)))
    (dev-store *sb* off v mask))
  nil)

(defdevice t210-sb :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *sb* off)
  :rest-write ((dev-store *sb* off v mask)))
;; SB_CSR: PIROM_DISABLE (4) and NS_RST_VEC_WR_DIS (1) are sticky-1
(defdevreg t210-sb csr #x200 :access :ro :read (dev-reg *sb* #x200)
  :write ((setf (dev-reg *sb* #x200)
            (logior (dev-merge (dev-reg *sb* #x200) v mask) (logand (dev-reg *sb* #x200) #x12)))))
;; SB_AA64_RESET_LOW and HIGH (230h, 234h), SB_CPU_RESET_VECTOR (300h): a non-secure write is dropped under
;; SB_CSR.NS_RST_VEC_WR_DIS
(defdevreg t210-sb aa64-reset (#x230 :count 2) :access :ro :read (dev-reg *sb* off)
  :write ((sb-vector-write off v mask)))
(defdevreg t210-sb cpu-reset-vector #x300 :access :ro :read (dev-reg *sb* #x300) :write ((sb-vector-write off v mask)))
(define-device-access t210-sb :read sb-regs-read :write sb-write)

(defun soc-cpu-reset-vector ()
  "the CPUs' AArch64 reset vector as SB_AA64_RESET_LOW and _HIGH hold it"
  (logior (ash (dev-reg *sb* #x234) 32) (logand (dev-reg *sb* #x230) (lognot 3))))

(declaim (inline soc-cpu-running))
(defun soc-cpu-running (n)
  "1 when core N (0-3) of the CCPLEX is out of reset, powered, and not halted by FLOW_CTLR:
   CPURESETn, CORERESETn and NONCPURESET clear; the partitions CRAIL, C0NC and the core's CEn on"
  (declare (type u32 n))
  (let ((ce (cond ((= n 0) 14) ((= n 1) 9) ((= n 2) 10) (t 11)))
        (pg (dev-reg *pmc* #x38)))
    (if (and (not (logbitp n *cpug-rst*)) (not (logbitp (+ 16 n) *cpug-rst*)) (not (logbitp 29 *cpug-rst*))
             (not (logbitp n *flow-cpu-halted*))
             (logbitp 0 pg) (logbitp 15 pg) (logbitp ce pg))
        1 0)))

(defun ctr-ticks (us)
  "the 19.2 MHz counts in US microseconds"
  (declare (type u64 us))
  (floor (* us 96) 5))

(defun soc-ctr-sync ()
  "recompute the counter's ticks of *soc-us* and bump its generation when *soc-us* was set directly"
  (unless (= *soc-us* *ctr-soc-us*)
    (setq *ctr-soc-us* *soc-us*
          *ctr-ticks-soc* (ctr-ticks *soc-us*)
          *soc-ctr-gen* (wrap 64 (+ *soc-ctr-gen* 1))))
  nil)

(declaim (inline soc-ctr-sync soc-counter soc-counter-gen))
(defun soc-counter ()
  "SysCtr0's count now: the CPUs' generic counter"
  (soc-ctr-sync)
  (if (logbitp 0 (dev-reg *sysctr* 0))
      (wrap 64 (+ *ctr-base* (- *ctr-ticks-soc* *ctr-ticks-us*)))
      *ctr-base*))
(defun soc-counter-gen ()
  "a value that changes whenever soc-counter may change"
  (soc-ctr-sync)
  *soc-ctr-gen*)



;; SYSCTR1 (7010_0000h): a read-only view of the system counter (UNVERIFIED live boot)
(defdevice t210-sysctr1 :size #x1000 :width 32 :lanes t :aligned t)
(defdevreg t210-sysctr1 cntcv0 #x00 :access :ro :read (ldb (byte 32 0) (soc-counter)))
(defdevreg t210-sysctr1 cntcv1 #x04 :access :ro :read (ldb (byte 32 32) (soc-counter)))
(define-device-access t210-sysctr1 :read sysctr1-read :write sysctr1-write)

(defun sysctr-set-count (off v mask)
  "a write of CNTCV0 (08h) or CNTCV1 (0Ch): that half of the count, from now on"
  (declare (type u32 off v mask))
  (let ((now (soc-counter)))
    (if (= off #x08)
        (setq *ctr-base* (logior (logand now (ash #xFFFFFFFF 32)) (dev-merge (ldb (byte 32 0) now) v mask)))
        (setq *ctr-base* (logior (ash (dev-merge (ldb (byte 32 32) now) v mask) 32) (ldb (byte 32 0) now))))
    (setq *ctr-us* *soc-us*
          *ctr-ticks-us* *ctr-ticks-soc*
          *soc-ctr-gen* (wrap 64 (+ *soc-ctr-gen* 1))))
  nil)

(defun sysctr-control (off v mask)
  "a write of any other register: the count stands where it is, then the register is stored"
  (declare (type u32 off v mask))
  (setq *ctr-base* (soc-counter))
  (dev-store *sysctr* off v mask)
  (setq *ctr-us* *soc-us*
        *ctr-ticks-us* *ctr-ticks-soc*
        *soc-ctr-gen* (wrap 64 (+ *soc-ctr-gen* 1)))
  nil)

(defdevice t210-sysctr :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *sysctr* off)
  :rest-write ((sysctr-control off v mask)))
(defdevreg t210-sysctr reg04 #x04 :access :ro :read (dev-reg *sysctr* #x04))
(defdevreg t210-sysctr cntcv0 #x08 :access :ro :read (ldb (byte 32 0) (soc-counter))
  :write ((sysctr-set-count off v mask)))
(defdevreg t210-sysctr cntcv1 #x0C :access :ro :read (ldb (byte 32 32) (soc-counter))
  :write ((sysctr-set-count off v mask)))
(define-device-access t210-sysctr :read sysctr-read :write sysctr-write)

(defun rtc-seconds ()
  "current T210 RTC seconds from *soc-us* + *rtc-sec-off* (UNVERIFIED live boot)"
  (wrap 32 (+ (wrap 32 (floor *soc-us* 1000000)) *rtc-sec-off*)))

(defun rtc-sync-irq ()
  "reflect RTC pending & masked alarm bits (SEC_ALARM0/1, MSEC_ALARM0) into LIC bank 0 bit 2 and GIC SPI 2 (IRQ 34) (UNVERIFIED live boot)"
  (let ((l (if (/= (logand (logand *rtc-intr-status* *rtc-intr-mask*) #x7) 0)
               1 0)))
    (declare (type u32 l))
    (unless (= l *soc-rtc-line*)
      (setq *soc-rtc-line* l)
      (lic-set-irq 2 l)
      (gic-spi *gic* (+ 32 2) l)))
  nil)

(defun rtc-check-alarm ()
  "latch RTC alarm pending bits (bit 0 SEC_ALARM0, bit 1 SEC_ALARM1, bit 2 MSEC_ALARM0) on one-shot match (UNVERIFIED live boot)"
  (let ((sec (rtc-seconds))
        (ms (wrap 32 (floor *soc-us* 1000))))
    (declare (type u32 sec ms))
    (when (and (/= (logand *rtc-armed* 1) 0)
               (/= *rtc-sec-alarm0* 0) (>= sec *rtc-sec-alarm0*))
      (setq *rtc-armed* (logand *rtc-armed* (lognot 1))
            *rtc-intr-status* (logior *rtc-intr-status* 1)))
    (when (and (/= (logand *rtc-armed* 2) 0)
               (/= *rtc-alarm1* 0) (>= sec *rtc-alarm1*))
      (setq *rtc-armed* (logand *rtc-armed* (lognot 2))
            *rtc-intr-status* (logior *rtc-intr-status* 2)))
    (when (and (/= (logand *rtc-armed* 4) 0)
               (/= *rtc-ms-alarm0* 0) (>= ms *rtc-ms-alarm0*))
      (setq *rtc-armed* (logand *rtc-armed* (lognot 4))
            *rtc-intr-status* (logior *rtc-intr-status* 4))))
  (rtc-sync-irq)
  nil)

(defun rtc-set-seconds (v mask)
  (declare (type u32 v mask))
  (let ((cur (wrap 32 (floor *soc-us* 1000000)))
        (want (dev-merge (rtc-seconds) v mask)))
    (setq *rtc-sec-off* (wrap 32 (- want cur))))
  (rtc-check-alarm)
  nil)

(defun rtc-arm (bit on)
  "an alarm register was written: the alarm is armed while it is not 0"
  (declare (type u32 bit))
  (setq *rtc-armed* (if on (logior *rtc-armed* bit) (logand *rtc-armed* (lognot bit))))
  (rtc-check-alarm)
  nil)

(defdevice t210-rtc :size #x400 :width 32 :lanes t :aligned t
  :rest (dev-read *rtc* off)
  :rest-write ((dev-store *rtc* off v mask)))
(defdevreg t210-rtc busy #x04 :access :ro :read 0)
(defdevreg t210-rtc seconds #x08 :access :ro :read (rtc-seconds) :write ((rtc-set-seconds v mask)))
(defdevreg t210-rtc shadow-seconds #x0C :access :ro :read *rtc-shadow-sec*)
;; MILLI_SECONDS latches SECONDS into SHADOW_SECONDS
(defdevreg t210-rtc milli-seconds #x10 :access :ro :read-acts t
  :read (progn (setq *rtc-shadow-sec* (rtc-seconds)) (mod (floor *soc-us* 1000) 1000)))
(defdevreg t210-rtc seconds-alarm0 #x14 :place *rtc-sec-alarm0* :write ((rtc-arm 1 (/= *rtc-sec-alarm0* 0))))
(defdevreg t210-rtc seconds-alarm1 #x18 :place *rtc-alarm1* :write ((rtc-arm 2 (/= *rtc-alarm1* 0))))
(defdevreg t210-rtc milli-seconds-alarm0 #x1C :place *rtc-ms-alarm0* :write ((rtc-arm 4 (/= *rtc-ms-alarm0* 0))))
(defdevreg t210-rtc intr-mask #x28 :place *rtc-intr-mask* :write ((rtc-check-alarm)))
(defdevreg t210-rtc intr-status #x2C :place *rtc-intr-status* :fields ((pending 0 32 :w1c)) :write ((rtc-sync-irq)))
(define-device-access t210-rtc :read rtc-read :write rtc-write)

;;; ---- FUSE (7000_F800h) and KFUSE (7000_FC00h) ------------------------------------------------

(defun fuse-locked-p ()
  "true when FUSE_DISABLEREGPROGRAM (02Ch bit 0) or FUSE_WRITE_ACCESS_SW (030h bit 0) locks writes"
  (or (logbitp 0 (dev-reg *fuse* #x02C))
      (logbitp 0 (dev-reg *fuse* #x030))))

(defun fuse-ctrl-exec (cmd)
  "execute a T210 FUSE_FUSECTRL command (1=READ, 2=WRITE) synchronously (UNVERIFIED live boot)"
  (declare (type u32 cmd))
  (let* ((idx (logand (dev-reg *fuse* #x004) #x7F))
         (reg-off (+ #x100 (ash idx 2))))
    (declare (type u32 idx reg-off))
    (cond ((= cmd 1)
           (setf (dev-reg *fuse* #x008) (fuse-read reg-off)))
          ((= cmd 2)
           (unless (fuse-locked-p)
             (setf (dev-reg *fuse* reg-off)
                   (logior (dev-reg *fuse* reg-off) (dev-reg *fuse* #x00C)))))))
  (setf (dev-reg *fuse* #x000) #x00040000)
  nil)

(defun fuse-word-write (off v mask)
  "a cached fuse word (100h..3FFh): written in bypass mode and unlocked; another register holds what is written"
  (declare (type u32 off v mask))
  (when (or (< off #x100) (>= off #x400)
            (and (logbitp 0 (dev-reg *fuse* #x024)) (not (fuse-locked-p))))
    (dev-store *fuse* off v mask))
  nil)

(defdevice t210-fuse :size #x400 :width 32 :lanes t :aligned t
  :rest (dev-read *fuse* off)
  :rest-write ((fuse-word-write off v mask)))
(defdevreg t210-fuse fusectrl #x000 :access :ro :read #x00040000 :write ((fuse-ctrl-exec (logand v #x3))))
(defdevreg t210-fuse fuserdata #x008 :access :ro :read (dev-reg *fuse* #x008))
(defdevreg t210-fuse fusewdata #x00C :access :ro :read (dev-reg *fuse* #x00C)
  :write ((unless (fuse-locked-p) (dev-store *fuse* #x00C v mask))))
(defdevreg t210-fuse fusebypass #x024 :access :ro :read (dev-reg *fuse* #x024)
  :write ((unless (logbitp 0 (dev-reg *fuse* #x02C)) (dev-store *fuse* #x024 v mask))))
(defdevreg t210-fuse privatekeydisable #x028 :place (dev-reg *fuse* #x028) :fields ((disable 0 32 :w1s)))
(defdevreg t210-fuse disableregprogram #x02C :place (dev-reg *fuse* #x02C) :fields ((disable 0 32 :w1s)))
;; WRITE_ACCESS_SW: bit 0 sticky-1, locked once DISABLEREGPROGRAM is set; it reads STATUS (16) while writes are locked
(defdevreg t210-fuse write-access-sw #x030 :access :ro
  :read (let ((w (dev-reg *fuse* #x030)))
          (if (fuse-locked-p) (logior w (ash 1 16)) w))
  :write ((unless (logbitp 0 (dev-reg *fuse* #x02C))
            (setf (dev-reg *fuse* #x030) (logior (dev-reg *fuse* #x030) (logand v 1))))))
;; PRIVATE_KEY0..4 read all ones once PRIVATEKEYDISABLE is set
(defdevreg t210-fuse private-key (#x1A4 :count 5) :access :ro
  :read (if (logbitp 0 (dev-reg *fuse* #x028)) #xFFFFFFFF (dev-reg *fuse* (+ #x1A4 (* 4 i))))
  :write ((fuse-word-write off v mask)))
(define-device-access t210-fuse :read fuse-read :write fuse-write)

(defun kfuse-key ()
  "KFUSE_KEYS: the word KEYADDR names; with AUTOINC (16) the address moves on"
  (let* ((addr (logand *kfuse-keyaddr* #xFF))
         (val (if (< addr 144) (aref *kfuse-keys* addr) 0)))
    (declare (type u32 addr val))
    (when (logbitp 16 *kfuse-keyaddr*)
      (let ((next (if (< addr 143) (+ addr 1) 0)))
        (declare (type u32 next))
        (setq *kfuse-keyaddr* (logior (logand *kfuse-keyaddr* #x10000) next))))
    val))

(defdevice t210-kfuse :size #x400 :width 32 :lanes t :aligned t
  :rest 0)
;; KFUSE_STATE: DONE (16) | CRCPASS (17) | CURADDR (5:0)
(defdevreg t210-kfuse state #x080 :access :ro :read (logior #x30000 (logand *kfuse-curaddr* #x3F)))
(defdevreg t210-kfuse errcount #x084 :access :ro :read 0)
(defdevreg t210-kfuse keyaddr #x088 :place *kfuse-keyaddr* :keep #x100FF)
(defdevreg t210-kfuse keys #x08C :access :ro :read (kfuse-key) :read-acts t)
(define-device-access t210-kfuse :read kfuse-read :write kfuse-write)

;;; ---- the bus ---------------------------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 32) (6144)) *soc-pages-said*) (type u64 *soc-last-unmapped*))
(defparameter *soc-pages-said* (make-array 6144 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *soc-last-unmapped* 0)

(defun soc-unmapped (pa)
  "an access no device takes: its 4 KiB page named once (in 5000_0000h-7FFF_FFFFh: a block not described
   holds what is written to it, in the wide space)"
  (declare (type u64 pa))
  (setq *soc-unmapped* (+ *soc-unmapped* 1) *soc-last-unmapped* pa)
  (if (and (>= pa #x50000000) (< pa #x80000000))
      (let* ((pg (ash (- pa #x50000000) -12)) (w (ash pg -5)) (b (logand pg 31)))
        (unless (logbitp b (aref *soc-pages-said* w))
          (setf (aref *soc-pages-said* w) (logior (aref *soc-pages-said* w) (ash 1 b)))
          (say 1 "nx soc: no device described at " (hex (logand pa #xFFFFF000) 8) ": its registers hold what is written")))
      (when (= (logand *soc-unmapped* (- *soc-unmapped* 1)) 0)
        (say 1 "nx soc: nothing at " (hex pa 8) ": reads 0, writes dropped")))
  nil)

(defun soc-mmio-plain-p (pa)
  (declare (type u64 pa))
  (and (>= pa #x50000000) (< pa #x80000000)))

;; the BPMP cache: a maintenance request (MAINT_REQ, 28h) is done at once: INT_RAW_EVENT (48h) MAINT_DONE (0);
;; INT_CLEAR (44h) clears raw events ([HEKATE] bdk/soc/bpmp.c). No cache is modelled
(defdevice t210-bpcache :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *bpcache* off)
  :rest-write ((dev-store *bpcache* off v mask)))
(defdevreg t210-bpcache maint-req #x28 :place (dev-reg *bpcache* #x28) :write ((dev-set-bits *bpcache* #x48 1)))
(defdevreg t210-bpcache int-clear #x44 :access :ro :read (dev-reg *bpcache* #x44)
  :write ((dev-clear-bits *bpcache* #x48 v)))
(define-device-access t210-bpcache :read bpcache-read :write bpcache-write)

;; MSELECT (5006_0000h): MSELECT_CONFIG_0 (00h) holds what is written; MSELECT_ERROR_STATUS_0 is W1C (UNVERIFIED live boot)
(defdevice t210-mselect :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *mselect* off)
  :rest-write ((dev-store *mselect* off v mask)))
(defdevreg t210-mselect error-status #x5C :place (dev-reg *mselect* #x5C) :fields ((error 0 32 :w1c)))
(define-device-access t210-mselect :read mselect-read :write mselect-write)

;; SOR1 (5458_0000h): SOR_PWR and SOR_LANE_SEQ_CTL clear SETTING_NEW (31) themselves (UNVERIFIED live boot)
(defdevice t210-sor1 :size #x40000 :width 32 :lanes t :aligned t
  :rest (dev-read *sor1* off)
  :rest-write ((dev-store *sor1* off v mask)))
(defdevreg t210-sor1 pwr #x550 :place (dev-reg *sor1* #x550) :keep #x7FFFFFFF)
(defdevreg t210-sor1 lane-seq-ctl #x554 :place (dev-reg *sor1* #x554) :keep #x7FFFFFFF)
(define-device-access t210-sor1 :read sor1-read :write sor1-write)

;; DPAUX1 (545C_0000h): DP_AUXCTL clears TRANSACTREQ (8) itself, DP_AUXSTAT reads idle, INTR_AUX is W1C (UNVERIFIED live boot)
(defdevice t210-dpaux1 :size #x40000 :width 32 :lanes t :aligned t
  :rest (dev-read *dpaux1* off)
  :rest-write ((dev-store *dpaux1* off v mask)))
(defdevreg t210-dpaux1 dp-auxctl #x038 :place (dev-reg *dpaux1* #x038) :keep #xFFFFFEFF)
(defdevreg t210-dpaux1 dp-auxstat #x03C :access :ro :read 0)
(defdevreg t210-dpaux1 intr-aux #x058 :place (dev-reg *dpaux1* #x058) :fields ((pending 0 32 :w1c)))
(define-device-access t210-dpaux1 :read dpaux1-read :write dpaux1-write)

(defun soctherm-status (off)
  "TSENSOR_STATUS0/1: VALID (31) while the sensor's CONFIG0.STOP (0) is 0"
  (declare (type u32 off))
  (let ((v (dev-read *soctherm* off)))
    (if (logbitp 0 (dev-read *soctherm* (logand off #x60)))
        (logand v #x7FFFFFFF)
        (logior v #x80000000))))

;; SOCTHERM (700E_2000h) (UNVERIFIED live boot)
(defdevice t210-soctherm :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *soctherm* off)
  :rest-write ((dev-store *soctherm* off v mask)))
(defdevreg t210-soctherm tsensor-status0 (#xC :count 4 :stride #x20) :access :ro :read (soctherm-status off))
(defdevreg t210-soctherm tsensor-status1 (#x10 :count 4 :stride #x20) :access :ro :read (soctherm-status off))
(defdevreg t210-soctherm sensor-temp1 #x088 :access :ro :read (dev-reg *soctherm* #x088))
(defdevreg t210-soctherm sensor-temp2 #x08C :access :ro :read (dev-reg *soctherm* #x08C))
(defdevreg t210-soctherm thermctl-intr-status #x0E0 :place (dev-reg *soctherm* #x0E0) :fields ((pending 0 32 :w1c)))
(define-device-access t210-soctherm :read soctherm-read :write soctherm-write)

;; MIPI_CAL (700E_3000h): STARTCAL (0) clears itself and sets CAL_DONE in the read-only STATUS (UNVERIFIED live boot)
(defdevice t210-mipi-cal :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *mipi-cal* off)
  :rest-write ((dev-store *mipi-cal* off v mask)))
(defdevreg t210-mipi-cal ctrl #x00 :place (dev-reg *mipi-cal* #x00)
  :write ((when (logbitp 0 written)
            (dev-clear-bits *mipi-cal* #x00 1)
            (dev-set-bits *mipi-cal* #x08 1))))
(defdevreg t210-mipi-cal status #x08 :access :ro :read (dev-reg *mipi-cal* #x08))
(define-device-access t210-mipi-cal :read mipi-cal-read :write mipi-cal-write)

;; RES_SEMA (6000_1000h): SHRD_SMP_STA, SET, CLR (UNVERIFIED live boot)
(defdevice t210-res-sema :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *res-sema* off)
  :rest-write ((dev-store *res-sema* off v mask)))
(defdevreg t210-res-sema sta #x00 :access :ro :read (dev-reg *res-sema* #x00))
(defdevreg t210-res-sema set #x04 :access :ro :read (dev-reg *res-sema* #x00) :write ((dev-set-bits *res-sema* #x00 v)))
(defdevreg t210-res-sema clr #x08 :access :ro :read (dev-reg *res-sema* #x00)
  :write ((dev-clear-bits *res-sema* #x00 v)))
(define-device-access t210-res-sema :read res-sema-read :write res-sema-write)

;; ARB_SEMA (6000_2000h): SMP_GNT_ST, GET, PUT, REQ_ST (UNVERIFIED live boot)
(defdevice t210-arb-sema :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *arb-sema* off)
  :rest-write ((dev-store *arb-sema* off v mask)))
(defdevreg t210-arb-sema sta #x00 :access :ro :read (dev-reg *arb-sema* #x00))
(defdevreg t210-arb-sema set #x04 :access :ro :read (dev-reg *arb-sema* #x00) :write ((dev-set-bits *arb-sema* #x00 v)))
(defdevreg t210-arb-sema clr #x08 :access :ro :read (dev-reg *arb-sema* #x00)
  :write ((dev-clear-bits *arb-sema* #x00 v)))
(defdevreg t210-arb-sema req-st #x0C :access :ro :read 0)
(define-device-access t210-arb-sema :read arb-sema-read :write arb-sema-write)

;; IPATCH (6001_DC00h): IPATCH_SELECT enables slots 0..11; IPATCH_REGS (04h..30h) hold what is written (UNVERIFIED live boot)
(defdevice t210-ipatch :size #x400 :width 32 :lanes t :aligned t
  :rest (dev-read *ipatch* off)
  :rest-write ((dev-store *ipatch* off v mask)))
(defdevreg t210-ipatch select #x00 :place (dev-reg *ipatch* #x00) :keep #xFFF)
(define-device-access t210-ipatch :read ipatch-read :write ipatch-write)

(defun usb1-run (nv)
  "USBCMD.RUN during the boot ROM's coldboot: RCM mode entered"
  (declare (type u32 nv))
  (when (and (= *soc-irom-loaded* 1) (logbitp 0 nv) (= *usb1-rcm-entered* 0))
    (setq *usb1-rcm-entered* 1)
    (say 1 "nx usb1: RCM mode entered (USBCMD.RUN=1 during iROM coldboot, strap=" (hex *soc-strap-opt-a* 8) ")"))
  nil)

;; USB1/USBD (7D00_0000h) (UNVERIFIED live boot)
(defdevice t210-usb1 :size #x4000 :width 32 :lanes t :aligned t
  :rest (dev-read *usb1* off)
  :rest-write ((dev-store *usb1* off v mask)))
(defdevreg t210-usb1 usbcmd #x140 :place (dev-reg *usb1* #x140) :keep #xFFFFFFFD
  :write ((usb1-run (dev-reg *usb1* #x140))))
(defdevreg t210-usb1 usbsts #x144 :place (dev-reg *usb1* #x144) :fields ((status 0 32 :w1c)))
(defdevreg t210-usb1 portsc1 #x174 :access :ro :read (dev-reg *usb1* #x174)
  :write ((setf (dev-reg *usb1* #x174) (logior (logand (dev-merge (dev-reg *usb1* #x174) v mask) #xFFFFFED5)
                                               (logand (dev-reg *usb1* #x174) #x2A (wrap 32 (lognot v)))))))
(defdevreg t210-usb1 endptsetupstat #x1AC :place (dev-reg *usb1* #x1AC) :fields ((status 0 32 :w1c)))
;; a write of ENDPTPRIME or ENDPTFLUSH is done at once
(defdevreg t210-usb1 endptprime #x1B0 :access :ro :read (dev-reg *usb1* #x1B0) :write ((setf (dev-reg *usb1* #x1B0) 0)))
(defdevreg t210-usb1 endptflush #x1B4 :access :ro :read (dev-reg *usb1* #x1B4) :write ((setf (dev-reg *usb1* #x1B4) 0)))
(defdevreg t210-usb1 endptstat #x1B8 :access :ro :read 0)
(defdevreg t210-usb1 endptcomplete #x1BC :place (dev-reg *usb1* #x1BC) :fields ((complete 0 32 :w1c)))
;; USB_SUSP_CTRL: bit 7 reads as the inverse of bit 11
(defdevreg t210-usb1 susp-ctrl #x400 :place (dev-reg *usb1* #x400) :keep #xFFFFFF7F
  :read (let ((w (dev-reg *usb1* #x400)))
          (if (logbitp 11 w) (logand w #xFFFFFF7F) (logior w #x80))))
(define-device-access t210-usb1 :read usb1-read :write usb1-write)

(defun actmon-avg-count (base)
  "DEV_AVG_COUNT of the device whose registers begin at BASE: INIT_AVG while the device is enabled (31)"
  (declare (type u32 base))
  (if (logbitp 31 (dev-reg *actmon* base))
      (dev-reg *actmon* (+ base #x0C))
      (dev-reg *actmon* (+ base #x20))))

;; ACTMON (6000_C800h): GLB_STATUS and seven devices of 40h from 80h (UNVERIFIED live boot)
(defdevice t210-actmon :size #x400 :width 32 :lanes t :aligned t
  :rest (dev-read *actmon* off)
  :rest-write ((dev-store *actmon* off v mask)))
(defdevreg t210-actmon glb-status #x000 :access :ro :read (dev-reg *actmon* #x000))
(defdevreg t210-actmon dev-count (#x9C :count 7 :stride #x40) :access :ro :read (dev-reg *actmon* (+ #x9C (* #x40 i))))
(defdevreg t210-actmon dev-avg-count (#xA0 :count 7 :stride #x40)
  :access :ro :read (actmon-avg-count (+ #x80 (* #x40 i))))
(defdevreg t210-actmon dev-intr-status (#xA4 :count 7 :stride #x40) :place (dev-reg *actmon* (+ #xA4 (* #x40 i)))
  :fields ((pending 0 32 :w1c)))
(define-device-access t210-actmon :read actmon-read :write actmon-write)

(defun qspi-go (nv)
  "GO (31) of COMMAND1 or DMA_CTL: the transfer is done at once, TRANS_STATUS.RDY (30)"
  (declare (type u32 nv))
  (when (logbitp 31 nv)
    (dev-set-bits *qspi* #x010 #x40000000))
  nil)

;; QSPI (7041_0000h) (UNVERIFIED live boot)
(defdevice t210-qspi :size #x1000 :width 32 :lanes t :aligned t
  :rest (dev-read *qspi* off)
  :rest-write ((dev-store *qspi* off v mask)))
(defdevreg t210-qspi command1 #x000 :place (dev-reg *qspi* #x000) :keep #x7FFFFFFF :write ((qspi-go v)))
(defdevreg t210-qspi trans-status #x010 :place (dev-reg *qspi* #x010) :fields ((rdy 30 1 :w1c)))
(defdevreg t210-qspi fifo-status #x014 :access :ro :read (logior (dev-reg *qspi* #x014) #x00400005)
  :write ((setf (dev-reg *qspi* #x014)
                (logior (logand (dev-reg *qspi* #x014) (wrap 32 (lognot (logior (logand v #xC00001F0) #x0000C000))))
                        #x00400005))))
(defdevreg t210-qspi dma-ctl #x020 :place (dev-reg *qspi* #x020) :keep #x7FFFFFFF :write ((qspi-go v)))
;; TX_FIFO, RX_FIFO
(defdevreg t210-qspi tx-fifo #x108 :access :ro :read 0)
(defdevreg t210-qspi rx-fifo #x188 :access :ro :read 0)
(define-device-access t210-qspi :read qspi-read :write qspi-write)

;; the last 64 device accesses (a repeat of the last one not counted): physical address, value, 1 a write;
;; for the reports of a payload gone wrong (SOC-SAY-ACCESSES)
(declaim (type (simple-array (unsigned-byte 32) (192)) *soc-ring*) (type u32 *soc-ring-n*))
(defparameter *soc-ring* (make-array 192 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *soc-ring-n* 0)

(defun soc-note (pa v w)
  (declare (type u64 pa) (type u32 v w))
  (unless (or (< pa #x50000000) (>= pa #x80000000) (= pa #x60005010)
              (and (>= pa +tzram+) (< pa (+ +tzram+ +tzram-size+))))
    (let ((last (* 3 (logand (- *soc-ring-n* 1) 63))))
      (unless (and (> *soc-ring-n* 0) (= (aref *soc-ring* last) (wrap 32 pa))
                   (= (aref *soc-ring* (+ last 1)) v) (= (aref *soc-ring* (+ last 2)) w))
        (let ((k (* 3 (logand *soc-ring-n* 63))))
          ;; --log 2: an access to the APE's space (702C_0000h-702F_FFFFh, no device of it described), a
          ;; run of the same access said once
          (when (and (>= pa #x702C0000) (< pa #x70300000))
            (if (= w 1)
                (say 2 "nx soc: APE write " (hex pa 8) " " (hex v 8))
                (say 2 "nx soc: APE read " (hex pa 8) " " (hex v 8))))
          ;; and to XUSB's: the host (7009_0000h-7009_FFFFh, PADCTL at its F000h) and the device (700D_0000h-700D_9FFFh)
          (when (or (and (>= pa #x70090000) (< pa #x700A0000)) (and (>= pa #x700D0000) (< pa #x700DA000)))
            (if (= w 1)
                (say 2 "nx soc: XUSB write " (hex pa 8) " " (hex v 8))
                (say 2 "nx soc: XUSB read " (hex pa 8) " " (hex v 8))))
          (setf (aref *soc-ring* k) (wrap 32 pa) (aref *soc-ring* (+ k 1)) v (aref *soc-ring* (+ k 2)) w)
          (setq *soc-ring-n* (+ *soc-ring-n* 1))))))
  nil)

(defun soc-say-accesses ()
  "the last 64 device accesses, oldest first"
  (let ((n (min 64 *soc-ring-n*)))
    (dotimes (j n)
      (let ((k (* 3 (logand (+ (- *soc-ring-n* n) j) 63))))
        (say 0 "  " (udec (aref *soc-ring* (+ k 2))) " " (hex (aref *soc-ring* k) 8) " "
             (hex (aref *soc-ring* (+ k 1)) 8)))))
  nil)

(defun soc-tsec-keys ()
  "the SE's key slots 12 (the TSEC key) and 13 (the TSEC root key) as a keygen firmware leaves them ([AMS]
   libexosphere pkg1_se_key_slots.hpp: AesKeySlot_Tsec, AesKeySlot_TsecRoot): the HLE answer's half on the board"
  (dotimes (i 8) (setf (aref (tse-keys *se*) (+ (* 16 12) i)) 0 (aref (tse-keys *se*) (+ (* 16 13) i)) 0))
  (dotimes (i 4)
    (setf (aref (tse-keys *se*) (+ (* 16 12) i)) (aref *tsec-keys* i)
          (aref (tse-keys *se*) (+ (* 16 13) i)) (aref *tsec-keys* (+ 4 i))))
  nil)

(defun soc-irom-disabled-p ()
  "true when SB_CSR.PIROM_DISABLE (6000_C200h bit 4) locks out the internal boot ROM"
  (logbitp 4 (dev-reg *sb* #x200)))

(defun soc-irom-read32 (off)
  "read a little-endian word from the loaded T210 iROM at byte offset OFF with live IPATCH halfword patching; 0 when unloaded or disabled"
  (declare (type u64 off))
  (if (or (= *soc-irom-loaded* 0) (soc-irom-disabled-p) (> (+ off 3) (- +irom-size+ 1)))
      0
      (let ((w (logior (aref *soc-irom* off)
                       (ash (aref *soc-irom* (+ off 1)) 8)
                       (ash (aref *soc-irom* (+ off 2)) 16)
                       (ash (aref *soc-irom* (+ off 3)) 24)))
            (sel (dev-reg *ipatch* #x00)))
        (declare (type u32 w sel))
        (when (and (< off +irom-size+) (/= sel 0))
          (let ((hw0 (wrap 32 (ash off -1)))
                (hw1 (wrap 32 (ash (+ off 2) -1))))
            (declare (type u32 hw0 hw1))
            (dotimes (slot 12)
              (when (logbitp slot sel)
                (let* ((reg (dev-reg *ipatch* (+ #x04 (ash slot 2))))
                       (poff (ash reg -16))
                       (pval (logand reg #xFFFF)))
                  (declare (type u32 reg poff pval))
                  (when (= poff hw0)
                    (setq w (logior (logand w #xFFFF0000) pval)))
                  (when (= poff hw1)
                    (setq w (logior (logand w #x0000FFFF) (ash pval 16)))))))))
        w)))

(defun soc-load-irom (buf len)
  "load LEN bytes (1..+IROM-SIZE+) from flat guest/stage address BUF into *SOC-IROM* -> 1 on success, 0 on bad LEN"
  (declare (type u32 buf len))
  (if (or (= len 0) (> len +irom-size+))
      0
      (progn
        (dotimes (i len)
          (setf (aref *soc-irom* i) (mem-read 8 (+ buf i))))
        (loop for i from len below +irom-size+ do
          (setf (aref *soc-irom* i) 0))
        (setq *soc-irom-loaded* 1)
        (soc-init-evp-defaults)
        1)))

(defun soc-load-fuse-word (off val)
  "populate cached T210 FUSE register at OFF (100h..3FCh) directly at coldboot, bypassing FUSEBYPASS"
  (declare (type u32 off val))
  (when (and (>= off #x100) (< off #x400))
    (setf (dev-reg *fuse* (logand off #x3FC)) val))
  nil)

(defun soc-load-fuses (buf len)
  "load a raw 1024-byte T210 FUSE register image from flat BUF (words 100h..3FCh) -> 1 on success, 0 otherwise"
  (declare (type u32 buf len))
  (if (/= len #x400)
      0
      (progn
        (loop for off from #x100 below #x400 by 4 do
          (setf (dev-reg *fuse* off) (mem-read 32 (+ buf off) :le)))
        1)))

(defun soc-sbk ()
  "the SE's key slot 14 as the boot ROM leaves it: the SBK, *TSEC-KEYS* words 8-11 (zeros when --keys has no
   secure_boot_key: a console of its own, whose device and BIS keys tools/emummc derives the same way).
   Also mirrors the SBK into FUSE_PRIVATE_KEY0..3 (1A4h..1B0h)."
  (dotimes (i 8) (setf (aref (tse-keys *se*) (+ (* 16 14) i)) 0))
  (dotimes (i 4)
    (let ((w (aref *tsec-keys* (+ 8 i))))
      (setf (aref (tse-keys *se*) (+ (* 16 14) i)) w
            (dev-reg *fuse* (+ #x1A4 (* 4 i))) w)))
  nil)

;; The XUSB complex's windows ([T210TRM] 2.1, Table 1: XUSB_HOST 7009_0000h-7009_9FFFh, XUSB_PADCTL
;; 7009_F000h, XUSB_DEV 700D_0000h-700D_9FFFh; the host's and the device's IPFS at their 9000h and PCI config at
;; their 8000h, 22.16.8, 22.16.9, 22.16.13, 22.16.14): the blocks of dev/soc/tegra/xusb.lisp
;; Minimal T210 Falcon media engine MMIO model (UNVERIFIED live boot):
;; 0=VIC 5434_0000h, 1=NVJPG 5438_0000h, 2=NVDEC 5448_0000h, 3=NVENC 544C_0000h.
(defdevice t210-falcon :size #x10000 :width 32 :lanes t :aligned t :with ((eng u32)))
(defdevreg t210-falcon irqsset #x1000 :access :ro :read 0
  :write ((setf (aref *media-irqstat* eng) (logior (aref *media-irqstat* eng) v))))
(defdevreg t210-falcon irqsclr #x1004 :access :ro :read 0
  :write ((setf (aref *media-irqstat* eng) (logand (aref *media-irqstat* eng) (wrap 32 (lognot v))))))
(defdevreg t210-falcon irqstat #x1008 :access :ro :read (aref *media-irqstat* eng))
(defdevreg t210-falcon irqmset #x1010 :access :ro :read 0
  :write ((setf (aref *media-irqmask* eng) (logior (aref *media-irqmask* eng) v))))
(defdevreg t210-falcon irqmclr #x1014 :access :ro :read 0
  :write ((setf (aref *media-irqmask* eng) (logand (aref *media-irqmask* eng) (wrap 32 (lognot v))))))
(defdevreg t210-falcon irqmask #x1018 :access :ro :read (aref *media-irqmask* eng))
(defdevreg t210-falcon mailbox0 #x1040 :place (aref *media-mailbox0* eng))
(defdevreg t210-falcon mailbox1 #x1044 :place (aref *media-mailbox1* eng))
(defdevreg t210-falcon scratch #x1048 :place (aref *media-scratch* eng))
;; FALCON_IDLESTATE: idle. FALCON_HWCFG: minimal IMEM and DMEM
(defdevreg t210-falcon idlestate #x104C :access :ro :read 0)
;; FALCON_CPUCTL: STARTCPU (1) sets HALTED (4) at once, so that boot-wait loops do not hang
(defdevreg t210-falcon cpuctl #x1100 :place (aref *media-cpuctl* eng)
  :write ((when (logbitp 1 (aref *media-cpuctl* eng))
            (setf (aref *media-cpuctl* eng) (logior (logand (aref *media-cpuctl* eng) (lognot 2)) #x10)))))
(defdevreg t210-falcon bootvec #x1104 :place (aref *media-bootvec* eng))
(defdevreg t210-falcon hwcfg #x1108 :access :ro :read #x00000404)
(defdevreg t210-falcon dmactl #x110C :place (aref *media-dmactl* eng))
(define-device-access t210-falcon :read soc-media-read :write soc-media-write)

(defun soc-read32 (pa)
  "the aligned word at physical PA"
  (declare (type u64 pa))
  (let ((v (soc-read32-at pa)))
    (soc-note pa v 0)
    v))

;;; ---- what a line of the bus asks and does beside the device ----------------------------------

(defun soc-irom-at (off)
  "the boot ROM's word at OFF of its window: 0 while it is not loaded or is disabled"
  (declare (type u32 off))
  (if (or (= *soc-irom-loaded* 0) (soc-irom-disabled-p))
      0
      (soc-irom-read32 off)))

(defun soc-irom-vector (off)
  "its first words as the vectors at address 0"
  (declare (type u32 off))
  (if (soc-irom-disabled-p)
      0
      (soc-irom-read32 off)))

(defun soc-tzram-denied-p ()
  "does the SE's TZRAM lock refuse the non-secure world now?"
  (and (= *soc-ns* 1) (logbitp 0 (dev-reg *se* #x004))))

(defun soc-tzram-deny ()
  (when (= *wait-proving* 1) (setq *wait-broken* 1))
  (setq *soc-tzram-denied* (wrap 32 (+ *soc-tzram-denied* 1)))
  0)

(defun soc-dram-refused-p (a)
  "an access to DRAM that the MC's carveouts refuse, counted"
  (declare (type u64 a))
  (when (and (/= *soc-ns* 0) (tmc-dram-denied-p *mc* a *soc-ns*))
    (when (= *wait-proving* 1) (setq *wait-broken* 1))
    (setq *soc-tzdram-denied* (wrap 32 (+ *soc-tzdram-denied* 1)))
    t))

(defun soc-dram-read (a)
  (declare (type u64 a))
  (if (soc-dram-refused-p a) 0 (dev-dma-read32 a)))

(defun soc-dram-write (a v mask)
  (declare (type u64 a) (type u32 v mask))
  (unless (soc-dram-refused-p a)
    (dev-dma-write32 a (dev-merge (dev-dma-read32 a) v mask)))
  nil)

(defun soc-dc-incr (d off v mask)
  "DC_CMD_GENERAL_INCR_SYNCPT: its sync point now, or at a frame (dc.lisp, [T210TRM] 24.5.6)"
  (declare (type tegra-dc d) (type u32 off v mask))
  (when (and (= off 0) (logbitp 0 mask))
    (let ((i (tdc-general-syncpt d v)))
      (unless (= i +dc-no-syncpt+) (th1x-incr *host1x* i))))
  nil)

(defun soc-tsec-write (off v mask)
  (declare (type u32 off v mask))
  (let ((n (ttsec-answered *tsec*)))
    (ttsec-write *tsec* off v mask)
    (unless (= n (ttsec-answered *tsec*)) (soc-tsec-keys)))
  nil)

(defun soc-uart-none (a)
  "no UART between B and C: reads 0, a write is dropped"
  (declare (type u64 a))
  (soc-unmapped a)
  0)

(defun soc-se-write (off v mask)
  "SE_CRYPTO_SECURITY (008h) is locked by PMC_SEC_DISABLE (F4h) bit 0"
  (declare (type u32 off v mask))
  (unless (and (= off #x008) (logbitp 0 (dev-reg *pmc* #x0F4)))
    (tse-write-ns *se* off v mask *soc-ns*))
  nil)

(defun soc-emc-write (off v mask)
  (declare (type u32 off v mask))
  (temc-write *emc0* off v mask)
  (temc-write *emc1* off v mask)
  nil)

(defun soc-unclaimed-read (pa a)
  (declare (type u64 pa a))
  (when (= *wait-proving* 1) (setq *wait-broken* 1))
  (soc-unmapped pa)
  (if (soc-mmio-plain-p a) (dev-dma-read32 a) 0))

(defun soc-unclaimed-write (pa a v mask)
  (declare (type u64 pa a) (type u32 v mask))
  (soc-unmapped pa)
  (when (soc-mmio-plain-p a) (dev-dma-write32 a (dev-merge (dev-dma-read32 a) v mask)))
  nil)

;;; ---- the bus ---------------------------------------------------------------------------------

;; one aligned 32-bit word with the lanes a write selects; the UART, I2C, SPI, SDMMC and XUSB groups one line an instance
(defbusmap soc-bus (:bits 60 :sizes (32) :order :le :lanes t :aligned :own
                    :default (:read (soc-unclaimed-read given a) :write (soc-unclaimed-write given a v mask)))
  (irom #x100000 #x18000
     :read (soc-irom-at off)
     :write :ignored)
  (irom-vectors #x0 #x40
     :when (= *soc-irom-loaded* 1)
     :read (soc-irom-vector off)
     :write :ignored)
  (iram #x40000000 #x40000
     :ram #x40000000
     :wide t)
  (tzram-refused #x7C010000 #x10000
     :when (soc-tzram-denied-p)
     :read (soc-tzram-deny)
     :write (soc-tzram-deny))
  (tzram #x7C010000 #x10000
     :ram #x7C010000
     :wide t)
  (dram #x80000000 #x200000000
     :window (#x80000000 *dram-size*)
     :read (soc-dram-read a)
     :write (soc-dram-write a v mask))
  (host1x #x50000000 #x4000
     :read (th1x-read *host1x* off)
     :write (th1x-write *host1x* off v mask))
  (bpcache #x50040000 #x1000
     :read bpcache-read
     :write bpcache-write)
  (gic-dist #x50041000 #x1000
     :read (gic-dist-read *gic* *soc-cpu* *soc-ns* off)
     :write (gic-dist-write *gic* *soc-cpu* *soc-ns* off v mask))
  (gic-cpu #x50042000 #x2000
     :read (gic-cpu-read *gic* *soc-cpu* *soc-ns* off)
     :write (gic-cpu-write *gic* *soc-cpu* *soc-ns* off v mask))
  (mselect #x50060000 #x1000
     :read mselect-read
     :write mselect-write)
  (dc #x54200000 #x40000
     :read (tdc-read *dc* off)
     :write (tdc-write *dc* off v mask)
     :after-write (soc-dc-incr *dc* off v mask))
  (dcb #x54240000 #x40000
     :read (tdc-read *dcb* off)
     :write (tdc-write *dcb* off v mask)
     :after-write (soc-dc-incr *dcb* off v mask))
  (dsi #x54300000 #x40000
     :read (tdsi-read *dsi* off)
     :write (tdsi-write *dsi* off v mask))
  (vic #x54340000 #x10000
     :read (soc-media-read 0 off)
     :write (soc-media-write 0 off v mask))
  (nvjpg #x54380000 #x10000
     :read (soc-media-read 1 off)
     :write (soc-media-write 1 off v mask))
  (nvdec #x54480000 #x10000
     :read (soc-media-read 2 off)
     :write (soc-media-write 2 off v mask))
  (nvenc #x544C0000 #x10000
     :read (soc-media-read 3 off)
     :write (soc-media-write 3 off v mask))
  (tsec #x54500000 #x40000
     :read (ttsec-read *tsec* off)
     :write (soc-tsec-write off v mask))
  (sor1 #x54580000 #x40000
     :read sor1-read
     :write sor1-write)
  (dpaux1 #x545C0000 #x40000
     :read dpaux1-read
     :write dpaux1-write)
  (gm20b #x57000000 #x1000000
     :read tgm20b-read
     :write tgm20b-write)
  (gm20b-bar1 #x58000000 #x1000000
     :read (tgm20b-bar1-read *mc* off)
     :write (tgm20b-bar1-write *mc* off v mask))
  (res-sema #x60001000 #x1000
     :read res-sema-read
     :write res-sema-write)
  (arb-sema #x60002000 #x1000
     :read arb-sema-read
     :write arb-sema-write)
  (lic #x60004000 #x600
     :read lic-read
     :write lic-write)
  (tmr #x60005000 #x1000
     :read tmr-read
     :write tmr-write)
  (car #x60006000 #x1000
     :read car-read
     :write car-write
     :after-write (soc-halt-bump))
  (flow #x60007000 #x1000
     :read flow-read
     :write flow-write
     :after-write (soc-halt-bump))
  (sb #x6000C000 #x800
     :read sb-regs-read
     :write sb-write)
  (actmon #x6000C800 #x400
     :read actmon-read
     :write actmon-write)
  (gpio #x6000D000 #x1000
     :read (tgpio-read *gpio* off)
     :write (tgpio-write *gpio* off v mask)
     :after-write (soc-bt-reset-line))
  (evp #x6000F000 #x400
     :read evp-read
     :write evp-write)
  (ipatch #x6001DC00 #x400
     :read ipatch-read
     :write ipatch-write)
  (apbdma #x60020000 #x1400
     :read (tapb-read *apbdma* off)
     :write (tapb-write *apbdma* off v mask)
     :after-write (soc-apbdma-run))
  (misc #x70000000 #x1000
     :read misc-read
     :write misc-write)
  (pinmux #x70003000 #x1000
     :read (dev-read *pinmux* off)
     :write pinmux-write)
  (uart-a #x70006000 #x40
     :read (tuart-read *uarta* off)
     :write (tuart-write *uarta* off v mask)
     :after (soc-serial))
  (uart-b #x70006040 #x40
     :read (tuart-read *uartb* off)
     :write (tuart-write *uartb* off v mask)
     :after (soc-serial))
  (uart-none #x70006080 #x180
     :read (soc-uart-none a)
     :write (soc-uart-none a)
     :after (soc-serial))
  (uart-c #x70006200 #x100
     :read (tuart-read *uartc* off)
     :write (tuart-write *uartc* off v mask)
     :after (soc-serial))
  (uart-d #x70006300 #x100
     :read (tuart-read *uartd* off)
     :write (tuart-write *uartd* off v mask)
     :after (soc-serial))
  (uart-e #x70006400 #x100
     :read (tuart-read *uarte* off)
     :write (tuart-write *uarte* off v mask)
     :after (soc-serial))
  (pwm #x7000A000 #x100
     :read pwm-read
     :write pwm-write)
  (i2c1 #x7000C000 #x400
     :read (ti2c-read *i2c1* off)
     :write (ti2c-write *i2c1* off v mask)
     :mirror #x100
     :after (soc-pd-alert))
  (i2c2 #x7000C400 #x100
     :read (ti2c-read *i2c2* off)
     :write (ti2c-write *i2c2* off v mask)
     :mirror #x100)
  (i2c3 #x7000C500 #x200
     :read (ti2c-read *i2c3* off)
     :write (ti2c-write *i2c3* off v mask)
     :mirror #x100)
  (i2c4 #x7000C700 #x900
     :read (ti2c-read *i2c4* off)
     :write (ti2c-write *i2c4* off v mask)
     :mirror #x100)
  (i2c5 #x7000D000 #x100
     :read (ti2c-read *i2c5* off)
     :write (ti2c-write *i2c5* off v mask)
     :mirror #x100)
  (i2c6 #x7000D100 #x100
     :read (ti2c-read *i2c6* off)
     :write (ti2c-write *i2c6* off v mask)
     :mirror #x100)
  (spi1 #x7000D400 #x200
     :read (tspi-read *spi1* off)
     :write (tspi-write *spi1* off v mask))
  (spi2 #x7000D600 #x200
     :read (tspi-read *spi2* off)
     :write (tspi-write *spi2* off v mask))
  (spi3 #x7000D800 #x200
     :read (tspi-read *spi3* off)
     :write (tspi-write *spi3* off v mask))
  (spi4 #x7000DA00 #x200
     :read (tspi-read *spi4* off)
     :write (tspi-write *spi4* off v mask))
  (rtc #x7000E000 #x400
     :read rtc-read
     :write rtc-write)
  (pmc #x7000E400 #xC00
     :read pmc-read
     :write pmc-write
     :after-write (soc-halt-bump))
  (fuse #x7000F800 #x400
     :read fuse-read
     :write fuse-write)
  (kfuse #x7000FC00 #x400
     :read kfuse-read
     :write kfuse-write)
  (se #x70012000 #x2000
     :read (tse-read-ns *se* off *soc-ns*)
     :write (soc-se-write off v mask))
  (mc #x70019000 #x1000
     :read (tmc-read *mc* off)
     :write (tmc-write-ns *mc* off v mask *soc-ns*))
  (emc #x7001B000 #x1000
     :read (temc-read *emc0* off)
     :write (soc-emc-write off v mask))
  (mc01 #x7001C000 #x2000
     :read (tmc-read *mc* off)
     :write (tmc-write-ns *mc* off v mask *soc-ns*)
     :mirror #x1000)
  (emc0 #x7001E000 #x1000
     :read (temc-read *emc0* off)
     :write (temc-write *emc0* off v mask))
  (emc1 #x7001F000 #x1000
     :read (temc-read *emc1* off)
     :write (temc-write *emc1* off v mask))
  (sdmmc1 #x700B0000 #x200
     :read (tsdmmc-read *sdmmc1* off)
     :write (soc-sdmmc-write 1 *sdmmc1* off v mask))
  (sdmmc2 #x700B0200 #x200
     :read (tsdmmc-read *sdmmc2* off)
     :write (soc-sdmmc-write 2 *sdmmc2* off v mask))
  (sdmmc3 #x700B0400 #x200
     :read (tsdmmc-read *sdmmc3* off)
     :write (soc-sdmmc-write 3 *sdmmc3* off v mask))
  (sdmmc4 #x700B0600 #x200
     :read (tsdmmc-read *sdmmc4* off)
     :write (soc-sdmmc-write 4 *sdmmc4* off v mask))
  (xusb-host #x70090000 #x8000
     :read (txusb-read *xusb* 3 off)
     :write (txusb-write *xusb* 3 off v mask)
     :mirror #x4000)
  (xusb-host-cfg #x70098000 #x1000
     :read (txusb-read *xusb* 2 off)
     :write (txusb-write *xusb* 2 off v mask))
  (xusb-host-ipfs #x70099000 #x1000
     :read (txusb-read *xusb* 1 off)
     :write (txusb-write *xusb* 1 off v mask))
  (xusb-padctl #x7009F000 #x1000
     :read (txusb-read *xusb* 0 off)
     :write (txusb-write *xusb* 0 off v mask))
  (xusb-dev #x700D0000 #x8000
     :read (txusb-read *xusb* 6 off)
     :write (txusb-write *xusb* 6 off v mask)
     :mirror #x4000)
  (xusb-dev-cfg #x700D8000 #x1000
     :read (txusb-read *xusb* 5 off)
     :write (txusb-write *xusb* 5 off v mask))
  (xusb-dev-ipfs #x700D9000 #x1000
     :read (txusb-read *xusb* 4 off)
     :write (txusb-write *xusb* 4 off v mask))
  (soctherm #x700E2000 #x1000
     :read soctherm-read
     :write soctherm-write)
  (mipi-cal #x700E3000 #x1000
     :read mipi-cal-read
     :write mipi-cal-write)
  (sysctr #x700F0000 #x1000
     :read sysctr-read
     :write sysctr-write)
  (sysctr1 #x70100000 #x1000
     :read sysctr1-read
     :write :ignored)
  (dfll #x70110000 #x400
     :read (tdfll-read *dfll* off *soc-us*)
     :write (tdfll-write *dfll* off v mask *soc-us*))
  (ape #x702C0000 #x40000
     :read (ape-read32-lines a)
     :write (ape-write32 a v mask))
  (qspi #x70410000 #x1000
     :read qspi-read
     :write qspi-write)
  (usb1 #x7D000000 #x4000
     :read usb1-read
     :write usb1-write))

;; Declarative quiescence for BPMP MMIO reads during wait-turn proofs (core/waitturn.lisp).
;; Units are BPMP instruction ticks: (+ (* *soc-us* +bpmp-insns-per-us+) *bpmp-tick*).
;;   - TMR TIMERUS_CNTR_1US (6000_5010h): (wrap 32 *soc-us*), stands still until the next microsecond.
;;   - SDMMC1..4 INT_STATUS (700B_0030h + i*200h) and PRESENT_STATE (700B_0024h + i*200h): pure read-only
;;     status, never changed by SOC-ADVANCE (only by writes, which break the turn).
;;   - RTC MILLI_SECONDS (7000_E010h) and SHADOW_SECONDS (7000_E00Ch): MILLI_SECONDS latches (rtc-seconds)
;;     into *rtc-shadow-sec* (idempotent within a millisecond) and returns (mod (floor *soc-us* 1000) 1000);
;;     both stand still until the next millisecond boundary.
;;   - RTC SECONDS (7000_E008h): stands still until the next second boundary.
;;   - BPCACHE INT_RAW_EVENT (5004_0048h): pure read-only, never changed by SOC-ADVANCE.
(define-wait-quiet soc-wait-quiet (pa)
  (#x60005010 4 :until (* (+ *soc-us* 1) +bpmp-insns-per-us+))
  (#x700B0030 4 :count 4 :stride #x200 :until #xFFFFFFFFFFFFFFFF)
  (#x700B0024 4 :count 4 :stride #x200 :until #xFFFFFFFFFFFFFFFF)
  (#x7000E010 4 :until (* (+ (floor *soc-us* 1000) 1) 1000 +bpmp-insns-per-us+))
  (#x7000E00C 4 :until (* (+ (floor *soc-us* 1000) 1) 1000 +bpmp-insns-per-us+))
  (#x7000E008 4 :until (* (+ (floor *soc-us* 1000000) 1) 1000000 +bpmp-insns-per-us+))
  (#x50040048 4 :until #xFFFFFFFFFFFFFFFF))

(declaim (inline soc-ram-fetch-word soc-ram-fetch-half))
(defun soc-ram-fetch-word (pa)
  "aligned 32-bit instruction word from IRAM or DRAM without side effects; #xFFFFFFFF elsewhere"
  (declare (type u32 pa))
  (let ((a (logand pa #xFFFFFFFC)))
    (declare (type u32 a))
    (cond ((and (>= a #x40000000) (< a #x40040000)) (dev-dma-read32 a))
          ((and (= *soc-ns* 0) (>= a #x80000000) (< (the u64 a) (+ #x80000000 *dram-size*))) (dev-dma-read32 a))
          (t #xFFFFFFFF))))

(defun soc-ram-fetch-half (pa)
  "aligned 16-bit Thumb instruction from IRAM or DRAM without side effects; #xFFFFFFFF elsewhere"
  (declare (type u32 pa))
  (let* ((a (logand pa #xFFFFFFFC))
         (w (cond ((and (>= a #x40000000) (< a #x40040000)) (dev-dma-read32 a))
                  ((and (= *soc-ns* 0) (>= a #x80000000) (< (the u64 a) (+ #x80000000 *dram-size*))) (dev-dma-read32 a))
                  (t #xFFFFFFFF))))
    (declare (type u32 a w))
    (if (= w #xFFFFFFFF) #xFFFFFFFF (ldb (byte 16 (if (logbitp 1 pa) 16 0)) w))))

(defun soc-read32-at (pa)
  (declare (type u64 pa))
  (unless (or (< pa #x50000000) (>= pa #x80000000))
    (setq *soc-last-read* pa)
    (unless (and (>= pa +tzram+) (< pa (+ +tzram+ +tzram-size+)))
      (if (= *wait-proving* 1)
          (soc-wait-quiet (wrap 32 pa))
          (when (or (= pa #x60005010) (= pa #x7000E010) (= pa #x700B0030) (= pa #x50040048))
            (setq *soc-wait-hint* 1)))))
  (soc-bus-read32 pa))

(defun soc-write32 (pa v mask)
  "the byte lanes MASK selects of V to the aligned word at physical PA"
  (declare (type u64 pa) (type u32 v mask))
  (when (= *wait-proving* 1) (setq *wait-broken* 1))
  (soc-note pa v 1)
  (setq *soc-touch-gen* (wrap 64 (+ *soc-touch-gen* 1)))
  (soc-bus-write32 pa v mask)
  nil)

(defun sdhci-iova (h a)
  "an SDMMC controller's bus address through the MC's SMMU, by its ASID register (SDHCI-CLIENT)"
  (declare (type sdhci h) (type u64 a))
  (if (= (sdhci-client h) 0) a (tmc-translate *mc* (sdhci-client h) a)))

(defun tse-iova (s a)
  "the SE's bus address through the MC's SMMU (MC_SMMU_SE_ASID, ABCh: spl's device address space, its linked
   lists from 8000_0000h, [AMS] spl_api_impl.cpp); an address below DRAM (IRAM, TZRAM: the secure monitor's own
   buffers) as it is. A model's choice, *unverified*: the T210's SE reaching the secure memories past the SMMU"
  (declare (type tegra-se s) (type u64 a) (ignore s))
  (if (< a #x80000000) a (tmc-translate *mc* #xABC a)))

(defun soc-sdmmc-write (n h o v mask)
  "a write to SDMMC controller N; with --log 2: each command, and the interrupt status it leaves"
  (declare (type u32 n o v mask) (type tegra-sdmmc h))
  (tsdmmc-write h o v mask)
  (when (and (= o #x0C) (logbitp 31 mask))
    (say 2 "nx sdmmc" (udec n) ": CMD" (udec (ldb (byte 6 24) v)) " arg " (hex (dev-read h 8) 8)
         " status " (hex (dev-read h #x30) 8) " blocks " (hex (dev-read h 4) 8) " adma " (hex (dev-read h #x5C) 8)
         (hex (dev-read h #x58) 8) " sdma " (hex (dev-read h 0) 8)))
  nil)

;;; ---- accesses of 8, 16 and 32 bits, as a CPU makes them ------------------------------------

(defun soc-read (pa size)
  "SIZE bytes (1, 2, 4) at physical PA, little-endian"
  (declare (type u64 pa) (type u32 size))
  (dev-lane-value (soc-read32 pa) pa size))

(defun soc-write (pa size v)
  "SIZE bytes (1, 2, 4) of V to physical PA"
  (declare (type u64 pa) (type u32 size v))
  (soc-write32 pa (wrap 32 (ash v (dev-lane-shift pa))) (dev-lane-mask pa size)))
