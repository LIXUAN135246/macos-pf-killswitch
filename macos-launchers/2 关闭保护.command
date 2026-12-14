#!/bin/bash
# 关闭断网保护（双击运行）。需要输入你自己的 Mac 登录密码（输入时屏幕不显示，这是正常的）。
# 这个文件放在仓库的 macos-launchers/ 里时，会用 ../scripts 里的脚本；
# 单独拿出去用的话，会改用已安装的 /Library/Application Support/pf-killswitch/ 里的脚本。
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$HERE/../scripts/lib.sh" ]; then S="$HERE/../scripts"
elif [ -f "/Library/Application Support/pf-killswitch/lib.sh" ]; then S="/Library/Application Support/pf-killswitch"
else echo "找不到脚本。请把 macos-launchers 文件夹放回仓库里，或先安装。"; read -r -p "按回车关闭……" _; exit 1; fi
if [ ! -f "$S/disable.sh" ]; then echo "找不到 $S/disable.sh（可能还没安装）。"; read -r -p "按回车关闭……" _; exit 1; fi
clear
echo "=============================="
echo "  关闭断网保护"
echo "=============================="
echo
echo "会关闭断网保护，并让它重启后也不会自动回来。之后你的网络不再受保护。"
echo
echo "【关闭之前请先做】"
echo "  1. 退出所有 AI 类应用（聊天机器人、编程助手等），它们在没有保护时可能直连。"
echo "  2. 在浏览器里按 Command+Q 完全退出浏览器，不是只关窗口。"
echo
read -r -p "已经做完了，继续请按回车（不想继续就直接关闭窗口）：" _
echo
echo "下面会让你输入 Mac 登录密码（看不到字符是正常的）。"
echo
sudo /bin/bash "$S/disable.sh"
RC=$?
echo
if [ "$RC" = 0 ]; then echo "结果：成功。保护已关闭。需要时再双击「3 开启保护」。"; else echo "结果：失败（退出码 ${RC}）。请把上面的文字截图给懂的人看，先不要重复点。"; fi
echo "可以关闭这个窗口了。"
read -r -p "按回车关闭……" _
