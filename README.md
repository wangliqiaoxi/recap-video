# Recap Video · 年度总结与旅行短片

把散落在手机和大疆相机里的照片、视频，剪成一条有时间线、地点和音乐的竖屏回顾短片。用 Codex 整理和初选素材，再在 Mac 本地的选片面板里决定保留哪些瞬间。

[功能简介](docs/功能简介.md) · [9 组可复制提示词](references/prompts.md) · [操作与参数](references/runbook.md) · [Skill 定义](SKILL.md)

## 试着这样说

> 用 $recap-video 整理我桌面的「旅行素材」，按拍摄日期和城市分组。先推荐一批镜头，打开面板让我挑。等我选好后，用文件夹里我提供的音乐，剪一条 90 秒的竖屏旅行短片。保留横屏全景，结尾慢慢淡出，再给我一份便于分享的压缩版。

## 工作流程

| 阶段 | 可以做什么 |
| --- | --- |
| 收集 | 分批扫描指定文件夹或已挂载的存储卡，保留素材编号，标记重复和疑似相似照片 |
| 选片 | 在本地网页查看照片和视频抽帧，点加号或减号选片，修改入点、日期、地点和备注 |
| 剪辑 | 分析本地配乐的节拍，按拍数安排镜头，调整横屏构图和关键动作，按需保留现场原声 |
| 字幕 | 按完整日期排列，支持「桂林 · 望城咖啡」和「美国 · Los Angeles」等格式，地标可另起一行 |
| 交付 | 输出 1080 × 1920、30 fps 的 MP4、镜头时间表及审片图，可另导出 HEVC 压缩版 |

## 安装到 Codex

适用于 macOS。需要 Python 3.10 或更高版本、Pillow、NumPy、Swift 编译器和系统自带的 afconvert。建议用项目虚拟环境安装 Python 依赖。首次运行会在工程目录编译 Swift 工具。

以下命令适用于尚未安装该技能的 Mac。私有仓库需要先用有访问权限的账号登录 GitHub CLI。

```bash
gh repo clone wangliqiaoxi/recap-video
cd recap-video
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install numpy Pillow
command -v swiftc afconvert
DEST="${CODEX_HOME:-$HOME/.codex}/skills/recap-video"
mkdir -p "$(dirname "$DEST")"
mkdir "$DEST" && cp -R SKILL.md agents assets references scripts "$DEST/"
```

在 Codex 新对话里调用 `$recap-video`。如果使用了上面的虚拟环境，请告诉 Codex 使用仓库的 `.venv/bin/python` 执行脚本。已经安装的用户可直接调用，更新时先比对本地改动。

## 使用边界

- 手机素材先导入 Mac，或把相机、存储卡连接为可读卷。重剪时需要能访问入选原片。
- 面板绑定本机回环地址，脚本在本地处理文件。请把素材库、选片记录和成片放在仓库之外。使用联网服务识别素材前，请确认允许分享的内容。
- 配乐由使用者提供，仓库不附带音乐、私人素材或字体文件。没有音乐时可以先做静音版。自动估拍适合节奏稳定的配乐，变速乐曲需人工复核。
- HEVC 版采用有损压缩，适合支持该格式的设备。请保留 H.264 主版本。
