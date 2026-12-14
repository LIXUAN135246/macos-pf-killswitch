#!/bin/bash
# 开启断网保护（双击运行）。需要输入你自己的 Mac 登录密码（输入时屏幕不显示，这是正常的）。
# 这个文件放在仓库的 macos-launchers/ 里时，会用 ../scripts 里的脚本；
# 单独拿出去用的话，会改用已安装的 /Library/Application Support/pf-killswitch/ 里的脚本。
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$HERE/../scripts/lib.sh" ]; then S="$HERE/../scripts"
elif [ -f "/Library/Application Support/pf-killswitch/lib.sh" ]; then S="/Library/Application Support/pf-killswitch"
else echo "找不到脚本。请把 macos-launchers 文件夹放回仓库里，或先安装。"; read -r -p "按回车关闭……" _; exit 1; fi
if [ ! -f "$S/enable.sh" ]; then echo "找不到 $S/enable.sh（请在仓库里运行）。"; read -r -p "按回车关闭……" _; exit 1; fi
clear
echo "=============================="
echo "  开启断网保护"
echo "=============================="
echo
echo "会安装并开启断网保护：代理客户端意外退出时，网络会被拦住，不会悄悄直连。"
echo "开启前请确认已把 config.sh 里的 RELAY_IP 改成你自己的代理服务器 IP。"
echo
echo "【提醒】在酒店/机场等需要网页登录的 Wi-Fi 上，先临时关闭保护，登录完成后再开启。"
echo
echo "下面会让你输入 Mac 登录密码（看不到字符是正常的）。"
echo
sudo /bin/bash "$S/enable.sh"
RC=$?
echo
if [ "$RC" = 0 ]; then echo "结果：成功。保护已开启。可以双击「1 查看状态」确认。"; else echo "结果：失败（退出码 ${RC}）。请把上面的文字截图给懂的人看，先不要重复点。"; fi
echo "可以关闭这个窗口了。"
read -r -p "按回车关闭……" _
