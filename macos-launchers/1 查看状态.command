#!/bin/bash
# 查看断网保护状态（双击运行）。需要输入你自己的 Mac 登录密码（输入时屏幕不显示，这是正常的）。
# 这个文件放在仓库的 macos-launchers/ 里时，会用 ../scripts 里的脚本；
# 单独拿出去用的话，会改用已安装的 /Library/Application Support/pf-killswitch/ 里的脚本。
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$HERE/../scripts/lib.sh" ]; then S="$HERE/../scripts"
elif [ -f "/Library/Application Support/pf-killswitch/lib.sh" ]; then S="/Library/Application Support/pf-killswitch"
else echo "找不到脚本。请把 macos-launchers 文件夹放回仓库里，或先安装。"; read -r -p "按回车关闭……" _; exit 1; fi
if [ ! -f "$S/status.sh" ]; then echo "找不到 $S/status.sh（可能还没安装）。"; read -r -p "按回车关闭……" _; exit 1; fi
clear
echo "=============================="
echo "  查看断网保护状态"
echo "=============================="
echo
echo "只看状态，不会修改任何东西。"
echo

echo "下面会让你输入 Mac 登录密码（看不到字符是正常的）。"
echo
sudo /bin/bash "$S/status.sh"
RC=$?
echo
if [ "$RC" = 0 ]; then echo "结果：成功。已显示在上面。"; else echo "结果：失败（退出码 ${RC}）。请把上面的文字截图给懂的人看，先不要重复点。"; fi
echo "可以关闭这个窗口了。"
read -r -p "按回车关闭……" _
