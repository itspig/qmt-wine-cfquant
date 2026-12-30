# qmt-wine-cfquant

在 Wine 容器里运行券商 QMT + CFQuant 的**生产运行镜像**与部署脚手架。

- 仓库：<https://github.com/itspig/qmt-wine-cfquant>（Public）
- 镜像：`ghcr.io/itspig/qmt-wine-cfquant:latest`（由 GitHub Actions 构建并推送到 GHCR）
- 基础镜像：`scottyhardy/docker-wine:stable-11.0-20260531`（Wine 11.0 / Ubuntu 24.04）
- 目标栈：QMT 3.12 + CFQuant 0.2.102（QMT、CFQuantHome 与账号数据不在本仓库）

> **重要：本仓库和镜像不包含 QMT 券商程序、Windows Python 3.12、CFQuantHome、QMT 账号、密码、API Key 或任何 `/work` 数据。**
> 这些专有/敏感文件由部署时挂载到容器的 `/work`。请勿把 `/work` 复制进 Git 仓库。

---

## 镜像包含什么

- Wine 11.0 基础环境（`scottyhardy/docker-wine:stable-11.0-20260531`）
- 无头桌面依赖：`Xvfb`、`openbox`、`x11vnc`、`scrot`、中文字体等
- 启动编排脚本：`scripts/entrypoint.sh`
- 健康检查：`scripts/healthcheck.sh`
- CFQuant Wine 兼容补丁重放脚本：`scripts/reapply_cfquant_wine_fix.py`
- 不需要也不会读取 `/work` 之外的 QMT 数据

## 首次部署挂载：不能只挂「QMT 程序 + workfile」两个目录

当前镜像是**轻量运行镜像**，不包含 Windows Python 3.12、CFQuant、CFQuantHome 或预置 Wine prefix。因此按当前设计，**只挂 QMT 程序目录和 workfile 数据目录不够**；还需要 Wine prefix 和 CFQuant 的 Windows Python/CFQuant 运行时。当前实际需要的三块内容是：

1. **QMT 证券程序目录**（QMT 安装目录，包含 `bin.x64`、`datadir`、`userdata`、`config`、`python`、`cfquant_managed`；Windows 路径 `C:\qmt`）
2. **CFQuant 工作目录（workfile）**：`pack/`，包含 `CFQuantHome`、`python312`（Windows Python 3.12 + `cfquant`）、`Pig/`（API key 等）、`cfquant_ctl.py`
3. **Wine prefix**：`wineprefix/`，包含 `system.reg`/`user.reg`、`dosdevices`、Windows 系统目录，以及 `C:\Program Files\Python312` 等运行库

现有 `compose.yaml` 为了方便迁移，使用 **`./data:/work` 一个整包挂载**（`data/wineprefix` + `data/pack`）；它不是“只挂两个目录”的安装器。若按目录拆分，建议至少是：

| 宿主机 | 容器内 | 内容 |
|---|---|---|
| `./qmt` | `/work/wineprefix/drive_c/东北证券NET专业版` | QMT 程序 + userdata + 策略/配置 |
| `./workfile` | `/work/pack` | CFQuantHome、Python312/CFQuant、Pig/API key、cfquant_ctl.py |
| `./wineprefix` | `/work/wineprefix` | Wine 注册表/系统目录（不含上面的 QMT 程序目录） |

拆分挂载需要同时保留 `drive_c/qmt` 指向 QMT 目录的链接；当前 `compose.yaml` 默认仍使用单卷 `./data:/work`。**若希望最终只需挂两个目录，就必须把 Windows Python + CFQuant + Wine prefix 预置进镜像，或使用预置 prefix 的基础镜像；这属于后续镜像改造，当前版本没有这样做，不要按“两目录即可”来准备。**

容器启动顺序：

1. 检查并应用 CFQuant `runtime_services.py` 的 Wine 兼容补丁；
2. 启动 `Xvfb :99`、`openbox`、`x11vnc:5900`；
3. 启动 QMT（默认 `C:\run_qmt.bat`）；
4. 等待 QMT 登录/策略加载（默认 45 秒，可调）；
5. 启动 CFQuant（默认 `C:\cfquant_ctl.py start`）；
6. 监听 QMT 启动器；QMT 退出时容器退出，交给 Docker `restart` 策略恢复。

## 目录结构

仓库：

```text
.
├── .github/workflows/container.yml   # GitHub Actions：构建并推送 GHCR 镜像
├── Dockerfile
├── compose.yaml
├── scripts/
│   ├── entrypoint.sh
│   ├── healthcheck.sh
│   └── reapply_cfquant_wine_fix.py
├── .dockerignore
├── .gitignore
└── README.md
```

部署数据目录（**由你在部署主机上准备，不入库**）：

```text
data/                                  # 容器内 /work
├── wineprefix/
│   └── drive_c/
│       ├── run_qmt.bat                # 启动 QMT 的批处理
│       ├── cfquant_ctl.py             # 可指向 /work/pack/cfquant_ctl.py
│       ├── qmt -> 东北证券NET专业版   # Windows 路径 C:\qmt（按实际 QMT 目录名）
│       ├── Program Files/Python312/   # QMT / CFQuant 使用的 Windows Python 3.12
│       └── 东北证券NET专业版/         # QMT 安装目录（或实际券商 QMT 路径）
└── pack/
    ├── python312/                     # 独立 Windows Python 3.12（CFQuant 服务）
    ├── CFQuantHome/                   # CFQuant 运行目录、日志、状态
    ├── cfquant_ctl.py
    └── Pig/Tools/cfquant-mcp/mag_key  # CFQuant HTTP API key（敏感，不入库）
```

> 现有部署已经具备这套数据；迁移时把原数据目录内容作为 `./data` 挂载即可（不要把账号、API key 或 QMT 文件提交到 Git）。
> 新环境需要自行准备 QMT 券商安装文件、登录授权、Windows Python 3.12 和 CFQuant 0.2.102。

`run_qmt.bat` 示例：

```bat
@echo off
cd /d C:\qmt\bin.x64
XtItClient.exe
```

`cfquant_ctl.py` 与 `CFQuantHome` 的路径需与你的数据一致；入口脚本默认使用 Windows 路径：

- `C:\run_qmt.bat`
- `C:\Program Files\Python312\python.exe`
- `C:\cfquant_ctl.py`

## 镜像构建（GitHub Actions）

Workflow：`.github/workflows/container.yml`

触发：

- push 到 `main`：构建并推送；
- push `v*` tag：按 SemVer 打 tag；
- Pull Request：只构建验证，不推送；
- `workflow_dispatch`：手动触发。

输出镜像：

```text
ghcr.io/itspig/qmt-wine-cfquant:latest
ghcr.io/itspig/qmt-wine-cfquant:sha-<commit>
```

GitHub Actions 使用 `GITHUB_TOKEN` 登录 GHCR，所需权限已在 workflow 中声明：

```yaml
permissions:
  contents: read
  packages: write
```

## 部署

GitHub Actions 在公开仓库的标准 GitHub-hosted runner 上不消耗私有仓库的月度额度（以 GitHub 官方计费说明为准）；当前仓库已设为 **Public**。**GHCR 包可见性独立于仓库**，目前匿名检查 `ghcr.io/itspig/qmt-wine-cfquant` 仍返回 401（包仍为私有），所以部署主机仍需登录，或者在 GitHub Packages 设置中把包改为 Public。

### 1. 登录 GHCR

当前包为私有，部署主机需要先登录；若之后把包设为 Public，可跳过这一步：

```bash
# 推荐使用有 read:packages 权限的 fine-grained PAT
echo "$GHCR_TOKEN" | docker login ghcr.io -u itspig --password-stdin
```

或在已经登录 `gh` 的本机临时使用：

```bash
gh auth token | docker login ghcr.io -u itspig --password-stdin
```

> 不要把 token 写入仓库、compose 或 README。

### 2. 准备数据目录

把准备好的 QMT/CFQuant 数据放到 `./data`（或修改 `compose.yaml` 的挂载路径）：

```bash
mkdir -p data
# 例：从旧安装目录复制（注意：这是在部署主机上执行，不是提交到 Git）
# cp -a /old/qmt-wine/. ./data/
```

确保 `data/wineprefix/drive_c/run_qmt.bat` 和 `data/pack/python312/Lib/site-packages/cfquant/runtime_services.py` 存在。

### 3. 启动

```bash
docker compose pull
docker compose up -d
docker compose logs -f qmt-wine
```

默认绑定：

- `127.0.0.1:15900 -> 5900`：x11vnc（无密码，仅本机）
- `127.0.0.1:8765 -> 8765`：CFQuant HTTP API（仅本机）

不要将 5900/8765 直接暴露到公网。需要远程访问时使用 SSH 隧道：

```bash
ssh -L 15900:127.0.0.1:15900 -L 8765:127.0.0.1:8765 <user>@<host>
```

常用环境变量（`compose.yaml` 可覆盖）：

| 变量 | 默认 | 说明 |
|---|---|---|
| `QMT_DATA_DIR` | `/work` | 数据挂载点 |
| `QMT_AUTOSTART` | `1` | 自动启动 QMT |
| `CFQUANT_AUTOSTART` | `1` | 自动启动 CFQuant |
| `QMT_BAT` | `C:\run_qmt.bat` | QMT 启动批处理 |
| `QMT_STARTUP_WAIT_SECONDS` | `45` | 等 QMT 登录/策略加载的时间 |
| `CFQUANT_PYTHON` | `C:\Program Files\Python312\python.exe` | Windows Python |
| `CFQUANT_CTL` | `C:\cfquant_ctl.py` | CFQuant 控制脚本 |
| `CFQUANT_API_KEY_FILE` | `/work/pack/Pig/Tools/cfquant-mcp/mag_key` | 健康检查用 API Key 文件 |
| `CFQUANT_WINE_FIX` | `1` | 启动时自动重放 Wine 兼容补丁 |
| `ENABLE_X11VNC` | `1` | 是否启动 x11vnc |
| `XVFB_SCREEN` | `1440x900x24` | Xvfb 分辨率/色深 |
| `X11VNC_PORT` | `5900` | 容器内 VNC 端口 |

内存与进程限制来自 `compose.yaml`：

```yaml
mem_limit: 3584m
memswap_limit: 3584m
pids_limit: 4096
```

当前实测 QMT + CEF 稳态约 3.1–3.3 GB，QMT 启动/登录峰值可达约 3.4–3.5 GB；**2G 会 OOM，3G 低于峰值**，因此保留 3.5 GiB。不要裁剪 CFQuant 状态监视/恢复调度器。

### 4. 验证

健康检查：

```bash
docker compose ps
docker inspect --format '{{.State.Health.Status}}' qmt-wine
```

API（key 文件只在主机/容器内读取，不打印）：

```bash
KEY=$(cat data/pack/Pig/Tools/cfquant-mcp/mag_key)
curl -fsS -H "X-API-Key: $KEY" http://127.0.0.1:8765/api/health
curl -fsS -H "X-API-Key: $KEY" http://127.0.0.1:8765/api/bindings/status
curl -fsS -H "X-API-Key: $KEY" 'http://127.0.0.1:8765/api/account?sections=asset,positions'
```

QMT 正常启动的判断：

- QMT 日志出现 `cfquant lite runtime config loaded path=embedded ... [cfquant 0.2.102]`
- `on_stock_asset` 回调出现
- `cfquant.normal.request` 和 `cfquant.trade.request` 在 `cfquant_pipe_hub_status.json` 中为 `ready`
- `/api/bindings/status` 为 `ready: true`、`native_ready: true`

QMT 3.12 首次加载策略可能先出现一次 `parse error`，随后自动重试成功；请等待并查看上述标记后再判断失败。若 QMT 启动较慢，可提高 `QMT_STARTUP_WAIT_SECONDS`。

### 5. 停止/调试

```bash
docker compose stop
```

只启动 X11/VNC、不自动启动 QMT/CFQuant：

```yaml
environment:
  QMT_AUTOSTART: "0"
  CFQUANT_AUTOSTART: "0"
```

然后进入容器手动检查：

```bash
docker exec -it qmt-wine bash
```

VNC 查看（仅本机）：连接 `127.0.0.1:15900`；该 VNC 无密码，请只在本机或 SSH 隧道后使用。不需要 VNC 时设置 `ENABLE_X11VNC=0`。

## CFQuant Wine 兼容性补丁（重要）

当前环境（Wine 11.0 + CPython 3.12）下有一个独立于 QMT 策略的服务端兼容问题：

- CFQuant 的 `PipeHubManager.status()` 会调用 `os.getppid()`；CPython 3.12 在 Windows 下通过 `PssCaptureSnapshot` 实现它；
- Wine 11.0 未实现该 API，导致 `winedbg` 冻结服务 worker；
- 入口脚本启动时会自动调用 `scripts/reapply_cfquant_wine_fix.py --apply`，在 `site-packages/cfquant/runtime_services.py` 中写入两处补丁：
  1. `PipeHubManager.status()` 优先信任 `cfquant_pipe_hub_status.json` 的 `running` + `channel_activity`，不进入 `os.getppid()`；
  2. `run_powershell_json()` 在 `CFQUANT_DISABLE_POWERSHELL` 默认启用时直接返回 `[]`（次要保护）。

CFQuant **升级会覆盖 `site-packages/cfquant/runtime_services.py`**，但容器重启/入口脚本会自动重放。也可以手动检查：

```bash
docker exec qmt-wine python3 /opt/qmt-wine/scripts/reapply_cfquant_wine_fix.py --check
docker exec qmt-wine python3 /opt/qmt-wine/scripts/reapply_cfquant_wine_fix.py --apply
```

如果新版本 CFQuant 的代码结构已变化，脚本会报错且不修改文件；此时需要人工检查，或在新版本上游修复后设置 `CFQUANT_WINE_FIX=0`。**不要为了省内存裁剪状态监视器/恢复调度器。**

补丁还会把 `PipeHubManager.status()` 中的 `owned_parent` 固定为 `False`，避免状态文件刚启动、`channel_activity` 为空时仍调用 `os.getppid()` 触发 Wine 未实现的 `PssCaptureSnapshot`。

### 关于 QMT 加密策略

Wine 下 QMT 加密策略（627426 字节 base64 格式）的加载未解决；当前方案使用 **managed 明文入口**（481071 字节，含 `EMBEDDED_RUNTIME_CONFIG`）作为 workaround。QMT 3.12 支持本地 Python 明文入口，当前桥接、查询和 `on_stock_asset` 回调正常。不要把“加密策略加载问题”和上面的 Pss `/os.getppid` 服务补丁混为一谈；两者是独立的。

## CFQuant 后续升级（当前是数据卷内升级）

当前镜像**不安装 CFQuant**；CFQuant 位于数据卷 `data/pack/python312/Lib/site-packages/cfquant`。因此 `docker compose pull` 只会更新 Wine/启动脚本，不会更新 CFQuant；升级需要在数据卷内进行。

推荐流程（维护窗口，避免盘中升级）：

1. 备份 `data/pack/python312`、`data/pack/CFQuantHome` 和 QMT 策略/配置（至少保留一份可回滚的 Python 目录）。
2. 停止容器，避免服务/QMT 正在加载半更新包：

   ```bash
   docker compose stop qmt-wine
   ```

3. 在同一个数据卷中用 Windows Python 升级 CFQuant（示例，版本按实际发布号替换）：

   ```bash
   docker compose run --rm --entrypoint bash qmt-wine -lc \
     'cd /work && LANG=zh_CN.GBK LC_ALL=zh_CN.GBK wine "C:\Program Files\Python312\python.exe" -m pip install --upgrade "cfquant==<版本>"'
   ```

   若 CFQuant 使用本地 wheel 或 Web 控制台的“项目更新”，按同样方式更新 `data/pack/python312`；离线环境可把 wheel 放到 `data/wheels` 后用 `pip install --upgrade /work/wheels/cfquant-<版本>-*.whl`。

4. 重新启动：

   ```bash
   docker compose up -d
   ```

5. 入口脚本会自动按新版本重新应用 `runtime_services.py` 的 Wine 补丁。检查：

   ```bash
   docker exec qmt-wine python3 /opt/qmt-wine/scripts/reapply_cfquant_wine_fix.py --check
   docker compose logs --tail=100 qmt-wine
   ```

6. 如果新版本的 `PipeHubManager.status()` / `run_powershell_json()` 代码结构变化，重放脚本会报错且不修改文件；需要人工检查并更新脚本，不能静默跳过。若新版本已在上游修复 Pss/`os.getppid` 问题，可设置 `CFQUANT_WINE_FIX=0` 跳过重放。
7. 升级可能让 CFQuant 重新生成 QMT managed 策略；QMT 3.12 首次加载可能先 `parse error` 后重试成功。请等到出现 `path=embedded` 和 `on_stock_asset` 回调，再验证 `/api/health`、`/api/bindings/status`、`/api/account`，并确认 `normal`/`trade` 均为 `ready`。

**更严格的版本化方案（可选，当前未做）**：把 Windows Python + CFQuant 也打进镜像，按 `cfquant` 版本打镜像 tag；部署时只挂 QMT 程序目录和 workfile 数据目录，升级变成 `docker compose pull` + 重启。当前仓库故意未把 CFQuant runtime 放进去，避免与 QMT/账号数据强耦合，也避免每次 CFQuant 升级都要重建 3.5GB 镜像。

## 构建细节

Dockerfile：

```dockerfile
FROM scottyhardy/docker-wine:stable-11.0-20260531
...
```

本地验证构建：

```bash
docker build -t qmt-wine-cfquant:local .
```

GitHub Actions 构建时平台为 `linux/amd64`。镜像推送要求仓库的 `GITHUB_TOKEN` 具有 `packages: write`，workflow 已声明。

## 已知限制

- **QMT 是券商专有桌面程序**，必须单独获取和授权；本仓库不提供 QMT 安装包。
- QMT + CEF 是主要内存来源（约 2.5 GB）；当前镜像保留完整状态监视/调度器与 VNC，内存约 3.5 GiB 上限。
- x11vnc 使用 `-nopw`，只应绑定本机/SSH 隧道；生产环境请额外加网络访问控制。
- Wine 11.0 缺少 `PssCaptureSnapshot` 等 API；升级 Wine、PlayOnLinux/WineHQ 版本前需重新验证服务补丁。
- 当前未做实盘下单验证；只验证了账户/持仓查询、`normal`/`trade` 通道就绪。
- QMT 自动重启的登录密码未在仓库/镜像中配置；生产环境需通过 QMT 配置或绑定配置单独设置，勿写入 Git。

## 相关项目

- [scottyhardy/docker-wine](https://hub.docker.com/r/scottyhardy/docker-wine)
- [CFQuant](https://cfquant.org/docs/deployment.html) / [cfquant on PyPI](https://pypi.org/project/cfquant/)
- [QMT 知识库](https://knowledge.thinktrader.net/docs/python/interface_operation.html)
