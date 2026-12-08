# 安装器源码

发行包使用 Windows 自带 PowerShell 5.1 和 .NET，不需要编译器、Python 或额外运行环境。

- Installer / Uninstaller：批处理入口，添加 .bat 后缀运行。
- Assets/Install.ps1：校验预编译资源、按 ID 修改汉化字段，统一备份、安装及还原。
- Assets/manifest.json：安装目标和 SHA-256 白名单。
- Assets/Locale/megumin-text.json：15 个中文名称、字幕字段；不改变技能机制。
- Assets/Installation：预编译 Unity 缓存资源。
- Assets/Audio：从对应干净原版银行生成的预编译语音银行，只替换惠惠普通觉醒的六段咏唱。其他 446 条音频与干净输入一致。

脚本直接解释运行，没有本项目的 EXE/DLL 编译步骤。运行时不联网、不下载程序、不改变全局执行策略；批处理为本次进程指定 RemoteSigned。若系统策略禁止运行脚本，请遵循本机管理员策略。

仓库保存安装器可读源码，Release 保存完整资源。Code ZIP 不是完整安装包。准备完整的 Megumin Mod 目录后，直接压缩该目录即可；不嵌套其他压缩包。SHA256SUMS.txt 是发布 ZIP 的校验值。

此目录结构参考 Roland 安装包。为保留汉化的其他内容以及可靠备份恢复，采用可读 PowerShell 脚本，而不是无校验的整目录覆盖。卸载从本机 Backup 恢复，不附带作者本机的卸载备份。

已在隔离文件夹验证 Windows PowerShell 5.1 安装、15 个文本字段及其他数据保持不变、卸载、版本拒绝、后装模组冲突拦截、写入失败回退。未在此次打包中启动游戏。
