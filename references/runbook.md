# 操作与参数

## 环境与目录

在 macOS 使用 Python 3.10 以上、Pillow、NumPy、Swift 编译器、系统 AVFoundation 和 afconvert。首次执行按需编译到工程的 cache。缺 Python 包时使用已有可用环境，必要时在项目内建虚拟环境。Figtree 可选，脚本有系统字体回退。以下为 shell 示例，按当前技能的真实位置、已授权素材位置与项目名代入。

```bash
S="${CODEX_HOME:-$HOME/.codex}/skills/recap-video"
R="$S/scripts/recap.py"
P="$HOME/Documents/回顾短片工程"
python3 -c 'import numpy, PIL'
command -v swiftc afconvert
python3 "$R" --help
```

工程与素材目录分开。保持原片位置可读，尤其是相机和存储卡。要离线剪时，可把用户需要的原片复制到持久目录后再扫描，保留原卡。项目含原始路径、缩略图和可能的定位信息，不能直接作为分享包。压缩包只包含技能自身。换机器或接受外部工程时，在可信的全新本地目录还原数据，重新编译 cache。

## 1　扫描与初选

```bash
python3 "$R" scan "$P" "$HOME/Desktop/本次素材"
python3 "$R" overview "$P"
```

接受一个或多个文件、目录。追加时在同一工程重复 scan 并给出实际卡目录，例如挂载卷的 DCIM。不要整盘递归。照片支持系统 ImageIO 可读的 HEIC、JPG、PNG 等，视频支持系统可解码的 MOV、MP4、M4V，音乐单独列在 library.json 的 music 中。短视频抽取 6 帧，超过 60 秒抽取 12 帧。抽帧使用原视频，首次扫描大卡可能较慢。相同路径按大小和修改时间复用预览。路径变化会获得新编号，原编号保持不变。同一路径替换过内容时复查旧入点。

查看 overview 下的编号图，每张最多 48 份，再按 library.json 中 frames 的 key 打开 thumbs 下同名 JPG。帧 time 是原片秒数。可用下列命令列出编号、原文件、时间、来源及重复关系。

```bash
python3 - "$P" <<'PY'
from pathlib import Path
import json,sys
for r in json.loads((Path(sys.argv[1])/'library.json').read_text())['items']:
    print(r['id'],Path(r['path']).name,r['time'],r['origin'],r.get('duplicate',''),r.get('similar',''))
PY
```

- metadata 取当地 EXIF 或视频元数据。filename 表示 DJI 文件名时钟。mtime 为文件修改时间，仅用于待核排序，确认前默认不烧录。设备时差、跨年补片、截图和二次导出尤其需要人工核对。对照用户行程可写显示日期，不改原件。未授权不要把私密坐标上传外部服务。
- duplicate 是逐字节相同，排片只留一个，手选优先。similar 是照片感知相似提示，不自动移出。视频的动作重复、同一次拍摄的不同剪辑和连拍仍需对照。不要把来源不明的照片直接判成人物身份。
- 在工程根目录新建或更新 curation.json，用实际编号作为键。它是初选源文件，用户修改单独保存在 choices.json，用户优先。未推荐的进入备选。先看素材再写初选，不把示例 ID 直接写进新工程。

```json
{
  "0001": {"keep":true,"label":"桂林 · 望城咖啡","note":"开场用人物互动"},
  "0002": {"keep":false,"note":"与前一张构图相近"},
  "0003": {"keep":true,"date":"2027-05-17","label":"马来西亚 · Kuala Lumpur","start":1.2},
  "0004": {"keep":true,"label":"美国 · Los Angeles · Santa Monica Beach"}
}
```

## 2　面板与跨轮选片

```bash
python3 "$R" panel "$P"
```

保留进程并把输出的本机 URL 交给用户。默认自动选空闲端口，需要固定地址时追加 `--port 18726` 或其他可用端口。仅绑定回环地址，面板读取预览，不提供原文件。关掉进程后重启同一工程即可。更新初选或补料后，在当前修改保存完成时刷新页面。

页面支持月份、类型、文本筛选，点击卡片加减，全图预览后可点视频抽帧或直接填入点、改日期、地点和备注。勾选与修改落盘后显示“已保存到项目”。重新打开时，手选的加入、移出、日期与入点都覆盖初选。“我加的”显示手动设为入选的素材。日期待核的素材要检查日期来源。只有在需要恢复时才用导出清单，导入会替换项目的手动选择。恢复到原工程，确保配套 curation.json 一致。

```bash
python3 "$R" import "$P" "/已确认的选片清单.json"
```

## 3　音乐与剪辑草案

```bash
python3 "$R" plan "$P" v01 --music "/本地已提供的音频.m4a" --seconds 145
```

静音版省略 --music。使用 --offset 指定音乐从原曲第几秒开始，--bpm 指定稳定节拍，--ending 指定尾句。脚本对用户文件做本地分析，估计固定节拍和相位，自动模式在网格附近 40 毫秒范围内吸附显著瞬态。手填 BPM 时默认不吸附。没有可用音乐时，静音草案按 120 BPM 估算，拿到配乐后重新 plan。歌曲长度不足时调整起点、片长或询问用户其他音源。

plan 生成 cuts/v01 目录。beats.json 记录音乐信息和检测结果，selection.json 留存该轮手动修改，edit.json 为可编辑剪辑源。先核实音乐前中后的强拍，检查是否检测为半速或倍速、首个强拍和副歌位置。节拍剧变或自由速度曲目需要按乐句重新分段定点，可在项目内调整 beats.py 的 grid，不能仅凭固定 BPM 声称逐拍准确。

- --seconds 为目标值，包含尾声。时长按整拍分配，落在 1/30 秒帧格。脚本分配初稿，需逐镜头审阅。主动核对手选新增、明确排除、提示的同场景重复和用户指定入点。重要段落的开头尽量落在小节或乐句重拍。
- edit.json 中 shots 顺序即放映顺序。id 指向项目编号，date 是显示日期如 `2027.05.17`，label 由空格包围的居中圆点分隔，第三段为地标。可留空。note 是剪辑备注，需由执行者落实，默认不显示。根据手选备注修订 src、beats 和布局。
- src 为原片秒数，beats 为正整数，speed 为播放倍率，x 为横向取景位置，范围 0 至 1。横屏默认 fit，主体等比完整显示并配虚化背景。竖屏默认 fill，超出画面部分裁掉，需确认人物和抬手动作。原片过短会停留尾帧，检查提示后调整入点、拍数或速度。
- 原视频音轨默认静音。配乐版要保留击球等现场声时，在相应视频镜头内增加 `"cue":{"source":1.73,"beat":3}`。source 为在该原片实测的音效峰值秒数，beat 为相对镜头起点的拍数，从 0 计。按此重新计算画面入点，并混入约半秒现场声。检查 cue 是否覆盖用户指定的 src。只在用户需要的片段使用，避开无关音乐和私人对话。
- volume 控制配乐增益，默认 0.72。tail 是最后镜头后额外留给渐隐与尾字的整拍数，ending 可改为空字符串。需要在完整视频播放完再收尾时调最后一镜的 beats。成片目标特别严格时，核对总拍数和偏差，可微调尾卡停留帧。
- 生成的 timeline.json 和镜头时间表是输出。改动在 curation.json、面板或 edit.json 完成。单改字幕或已有剪辑时，在 cuts 新建版本目录，只复制上一版 edit.json、beats.json 和 selection.json，修改副本。重新选片时用新版本号运行 plan 并按稳定编号迁移仍需保留的人工调整。

## 4　导出与质检

```bash
python3 "$R" render "$P" v01
python3 "$R" compress "$P" v01
python3 "$R" check "$P" v01
```

render 生成 H.264 master.mp4，配乐版包含音轨。compress 生成 HEVC small.mp4，默认 4.55 Mbps，可用 --mbps 调整。保留音轨，视频有损压缩。check 也由导出命令自动调用，断言时长、1080 × 1920、30 fps、音轨数量和时长，输出每个镜头中点及尾帧的抽帧图。渲染脚本按版本保护已有成片。

逐张查看 master-000.jpg、small-000.jpg 等。再重点看横屏、首帧、快切、长地名、用户指定帧、夜景、字幕遮挡、最后一杆和渐隐。必要时额外抽帧或实际播放，检查音量峰值与尾部静音、击球声同步和是否有明显压缩损失。文件存在或检查脚本返回成功不代表主观审片已完成。

仅压缩现有原片时，对符合本模板的 1080 × 1920、30 fps、标准方向 MP4 可直接编译并执行同一压缩器。其他分辨率、方向或帧率先适配，不能用固定输出参数硬套。输出路径用新文件名。

```bash
mkdir -p "$P/cache"
swiftc -O -suppress-warnings "$S/scripts/compress.swift" -o "$P/cache/compress"
"$P/cache/compress" "$原片" "$压缩版" 4550000
```

若用户指定桌面交付，复制前检查重名，保留项目原件。桌面原版用 cmp 与项目 master.mp4 对照。给出用户实际可访问的文件链接、文件大小和时长，标清压缩编码和未核实信息。
