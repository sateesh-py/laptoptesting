# ThinkPad T14 Gen 1 AMD: pre-purchase test kit

Two scripts check the laptop and print, for every test, the **measured value** and the **expected value or range**, graded:

- **PASS**: fine.
- **WARN**: check it, or use it to negotiate.
- **FAIL**: don't buy as-is.
- **INFO**: write it down.

Each script saves a report file.

| File | Where it runs | Time |
|---|---|---|
| `run-windows.cmd` + `check-laptop.ps1` | Windows already on the laptop | ~25 min |
| `check-laptop.sh` | Ubuntu live USB (SSD SMART, Linux drivers, sleep, fan, CPU temperature) | ~20 min |

## What to bring

1. **Pen drive A**: Ubuntu 26.04.1 ISO written with balenaEtcher. It boots with Secure Boot on and changes nothing on the laptop.
2. **Pen drive B** (USB 3 if you can): copy this `laptop-check` folder onto it. You run the scripts from it and use it to test the ports.
3. Optional:
   - a USB-C pen drive or a USB-C-to-A adapter
   - earphones
   - a microSD card
   - a LAN cable
   - your phone's hotspot (gives internet)
4. Ask the shop for an HDMI monitor.

## How to run

1. **Windows**
   - Plug in drive B and open it.
   - Right-click `run-windows.cmd` and choose **Run as administrator**.
   - Answer each prompt: `y` = OK, `n` = problem, Enter = skip.
2. **Ubuntu**
   - Shut down and plug in drive A (keep drive B in).
   - Power on, tap **F12**, choose the USB drive, then **Try Ubuntu**.
   - Connect to Wi-Fi.
   - Press Ctrl+Alt+T and run:

     ```
     sudo bash /media/ubuntu/<drive B>/laptop-check/check-laptop.sh
     ```

     To find drive B's name, type `/media/ubuntu/` and press Tab.
3. **Read the verdict** at the end. Any FAIL means don't buy until it's fixed or the price drops to cover it.

## Expected values (quick sheet)

| Test | Expected | Bad sign |
|---|---|---|
| Machine type | 20UD / 20UE | 20S0–20S3 (Intel T14) |
| CPU | Ryzen 5 PRO 4650U, 6 cores / 12 threads | anything else |
| RAM | as promised (16 GB), 3200 MT/s | less, or under 3200 |
| BIOS passwords | none (state 0) | supervisor or certificate lock (can't enable AMD-V or boot Linux) |
| Absolute / Computrace | Disable or Permanently Disable | Enable |
| Screen | 1920x1080 IPS | 1366x768 TN |
| SSD sequential read | 1,200–3,500 MB/s | under 600 |
| SSD wear (Percentage Used) | 0–20 % | over 50 % |
| SSD critical warning / media errors | 0x00 / 0 | anything else |
| SSD power-on hours | under 15,000 h | well above |
| Battery health | 80–100 % | under 70 % |
| Battery design capacity | ~50 Wh (50,000 mWh) | far off (non-original battery) |
| Battery cycles | 0–500 | over 1,000 |
| Idle power, 50 % brightness | 3–9 W | over 15 W |
| Charging | works on both USB-C ports, 65 W charger | port dead, 45 W charger |
| Sustained all-core clock, on charger | 2,600–3,600 MHz | under 2,100 (throttling) |
| CPU temperature under load | under 95 °C | over 100 °C |
| Fan under load | 2,000+ rpm | 0 rpm |
| USB ports with a USB 3 drive | 5000M (USB-C up to 10000M) | not detected, or 480M |
| Ethernet | 1000 Mb/s | no link |
| Hardware errors (WHEA / MCE) | 0 | any |

**Walk away if:**
- a supervisor password is set
- the battery is swollen
- the screen is 1366x768
- the RAM or SSD is smaller than promised
- the SSD shows media errors
- a port or charging test fails

## What the scripts can't test

- **Screen brightness:** look up the panel part number the scripts print. 250 nits is normal; 400 nits is the better panel.
- **Battery runtime:** test at home. 1 hour of video at 50 % brightness should use about 10–20 % of the battery.
- **RAM over a long run:** within the return window, boot memtest86+ (memtest.org) overnight. You want 0 errors.

## Testing the Windows script without Windows

`pwsh -NoProfile -File test/mock-windows.ps1` runs `check-laptop.ps1` with fake data for a good T14 and a bad laptop, in both automatic and interactive mode. Exit code 0 means all 4 runs gave the expected verdict with no errors. It can't prove the real Windows commands behave the same way; only a real Windows PC can do that.

## After you buy

- Update the BIOS.
- In the BIOS:
  - Security → Virtualization → AMD-V = On
  - Config → Power → Sleep State = Linux (if the sleep test failed)
- Fit your 16 GB stick only after the seller's return window, or after checking that opening the laptop doesn't void their warranty.
