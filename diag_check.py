import sys, time, re
try:
    import serial
except ImportError:
    print("[错误] 缺少 pyserial，请运行: python -m pip install pyserial")
    sys.exit(1)

port = sys.argv[1] if len(sys.argv) > 1 else "COM3"
send_cmd = sys.argv[2] if len(sys.argv) > 2 else None

print(f"[连接] 正在打开 {port} (115200)...")
try:
    s = serial.Serial(port, 115200, timeout=0.2)
except Exception as e:
    print(f"[失败] 无法打开串口 {port}: {e}")
    print("建议：关闭其他串口软件、检查驱动或更换数据线。")
    sys.exit(1)

if send_cmd:
    print(f"[发送] {send_cmd}")
    s.write(("\n" + send_cmd + "\n").encode("utf-8"))
    t0 = time.time()
    ok = False
    while time.time() - t0 < 3.5:
        line = s.readline().decode("utf-8", "ignore").strip()
        if line:
            print("  " + line)
            if "[PINS] saved" in line:
                ok = True
                break
    s.close()
    if ok:
        print("\n[成功] 屏幕引脚已永久保存并自动重启！请观察屏幕是否已点亮。")
    else:
        print("\n[提示] 未收到回执，请确认板子已刷入 v14.2 固件并已退出下载模式。")
    sys.exit(0)

try:
    s.setDTR(False)
    s.setRTS(True)
    time.sleep(0.08)
    s.setRTS(False)
except Exception:
    pass

buf = []
t0 = time.time()
last_ping = 0
while time.time() - t0 < 7.0:
    line = s.readline().decode("utf-8", "ignore").strip()
    if line:
        print("  " + line)
        buf.append(line)
    if time.time() - last_ping > 1.5:
        try:
            s.write(b"diag\n")
        except Exception:
            pass
        last_ping = time.time()
    joined = "\n".join(buf)
    if "[DIAG]" in joined and "[HB]" in joined:
        break

s.close()
raw = "\n".join(buf)
low = raw.lower()
print("\n================== 🩺 自动体检结论 ==================")
if not raw.strip():
    print("[异常] 未收到任何串口输出！")
    print("  1. 请确认使用带数据传输功能的 USB 线，并插在 UART/COM 口；")
    print("  2. 尝试在检测时按一下板子 RST 键；")
    print("  3. 如果刚刷完机，请拔插一次 USB 线。")
elif "waiting for download" in low:
    print("[异常] 板子卡在下载模式！请松开 BOOT 键并拔插 USB 或按一下 RST 键。")
elif "brownout detector" in low or "rst=BROWNOUT" in raw:
    print("[异常] 供电不足触发掉电重启（Brownout）！")
    print("  请更换 5V 1A/2A 手机充电头 + 短粗数据线，不要插电脑前置 USB 口。")
elif any(k in low for k in ("invalid header", "flash read err", "boot_app0", "ota data partition invalid")):
    print("[异常] 引导区/分区表损坏或烧录地址选错（常见于新板误刷了 0x10000）！")
    print("  请重新运行一键烧录工具，选 [1] 全量烧录 0x0 (CyberTank-Pro-v14.2-full.bin) 即可秒修！")
elif "psram" in low and any(k in low for k in ("fail", "error", "not found", "octal")):
    print("[异常] PSRAM 初始化失败！请核对芯片丝印必须为 ESP32-S3-N16R8（16M Flash + 8M OPI PSRAM）。")
else:
    m = re.search(r"\[DIAG\].*", raw)
    if m:
        line = m.group(0)
        kv = dict(p.split("=", 1) for p in line.replace("[DIAG]", "").strip().split() if "=" in p)
        issues = []
        if kv.get("ap") != "1":
            issues.append("Wi-Fi 热点启动失败（请换大电流 5V 充电头或长按 BOOT 5 秒重置）")
        if int(kv.get("psram", "0").replace("KB", "") or 0) < 4096:
            issues.append(f"未检测到 8MB PSRAM（当前 {kv.get('psram')}），请核对板子型号是否为 N16R8")
        if kv.get("dma") != "1":
            issues.append("屏幕 DMA 初始化异常")
        if not issues:
            print("[通过] 硬件与固件运行全部正常！")
            print(f"  芯片: {kv.get('chip')} | Flash: {kv.get('flash')} | PSRAM: {kv.get('psram')} | 帧率: {kv.get('fps')} FPS")
            print(f"  Wi-Fi 热点: {kv.get('ssid')} (正常) | IP: {kv.get('ap_ip')} | 当前屏幕引脚: {kv.get('pins')}")
            print("  提示：若此时屏幕仍白屏/黑屏/花屏，只是屏幕接线不同！")
            print("        运行本工具选 [4]（或手机连热点打开 192.168.4.1）切换屏幕引脚即可秒亮！")
        else:
            print("[异常] 固件已跑起来，但检测到硬件问题：")
            for idx, it in enumerate(issues, 1):
                print(f"  {idx}. {it}")
    elif "[HB]" in raw:
        print("[通过] 主程序运行正常！若没画面请选 [4] 切换屏幕引脚，若没 Wi-Fi 请长按 BOOT 键 5 秒重置。")
    else:
        print("[提示] 收到非标准日志，请把上方打印文字截图发给卖家排查。")
print("=====================================================")
