# 适用于 fnOS 的 1Panel V2 容器镜像

[English](README.md) | [简体中文](README.zh-CN.md)

这是一个非官方的 1Panel V2 容器化项目。镜像运行官方的 1Panel Core 和
Agent，并通过 `/var/run/docker.sock` 管理飞牛 fnOS 已有的 Docker 服务。

## 项目特点

- 使用固定版本并校验 SHA256 的官方 1Panel 程序；
- 提供 AMD64 和 ARM64 公共镜像；
- 只需 `compose.yaml` 和 `.env` 两个部署文件；
- 只有一个持久化数据目录挂载；
- 支持 WatchCow 识别，并提供实验性的 fnOS 原生 `.fpk` 适配层；
- 支持健康检查、首次初始化、重启和数据持久化。

> 本项目不是 1Panel 官方发行版。容器使用特权模式并拥有宿主机 Docker
> 管理权限，部署前请阅读下方的“已知限制”。

## 在 fnOS 上通过 Docker Compose 安装

### 第一步：创建 Compose 目录

先将下方的 `/path/to/docker` 替换为你在 fnOS 上实际使用的绝对路径：

```bash
mkdir -p /path/to/docker/compose/1panel
cd /path/to/docker/compose/1panel

curl -fsSLO https://raw.githubusercontent.com/lviaa/1panel-fnos/main/compose.yaml
curl -fsSL https://raw.githubusercontent.com/lviaa/1panel-fnos/main/.env.example -o .env
chmod 600 .env
```

Compose 目录中只包含两个文件：

```text
/path/to/docker/compose/1panel/
├── compose.yaml
└── .env
```

### 第二步：修改 `.env`

```dotenv
IMAGE_TAG=v2.2.3-r2

PANEL_DATA_DIR=/path/to/docker/data/1panel
PANEL_PORT=18080
PANEL_ENTRANCE=changeThisEntrance
PANEL_USERNAME=panelAdmin
PANEL_PASSWORD=Replace_With_Strong_Pass_123

PANEL_LANGUAGE=zh
PANEL_EDITION=cn
TZ=Asia/Shanghai
```

`PANEL_DATA_DIR` 必须是以 `/1panel` 结尾的绝对路径。镜像会自动推导 1Panel
内部需要的安装基目录，无需同时维护两个路径变量。

密码支持 8–30 位英文字母、数字以及 `_!@#$%*,.?`。`.env` 包含初始密码，
请保持文件权限为 `600`，不要提交到 Git 仓库。

### 第三步：创建数据目录

```bash
mkdir -p /path/to/docker/data/1panel
```

所有持久化内容都会直接存放在该目录下：

```text
/path/to/docker/data/1panel/
├── db/
├── apps/
├── backup/
├── log/
├── geo/
├── resource/
└── tmp/
```

部署只有一个数据目录挂载，另外还有一个必要的 Docker Socket：

```text
/path/to/docker/data/1panel -> 容器内相同的绝对路径
/var/run/docker.sock        -> /var/run/docker.sock
```

宿主机和容器内的绝对路径必须一致，因为 1Panel 会把应用挂载路径交给宿主机
Docker Daemon 处理。

### 第四步：检查并启动

```bash
docker compose config --quiet
docker compose pull
docker compose up -d
docker compose ps
docker compose logs --tail 200 1panel
```

访问地址：

```text
http://飞牛IP:18080/changeThisEntrance
```

## 网络说明

1Panel 管理容器使用 `network_mode: host`，不会加入或占用
`1panel-network`。

Agent 启动后，1Panel 会自行创建 `1panel-network` bridge 网络，供应用商店安装
的容器使用。管理容器的 host 网络与应用的 bridge 网络可以同时存在，不会产生
名称或地址冲突。

不建议把管理容器直接加入 `1panel-network`：该网络是在 Agent 启动后才创建的，
提前声明为外部依赖会产生启动顺序问题，同时会失去当前已经验证过的宿主机网络
行为。

### Nginx Proxy Manager 访问宿主机

Linux 上的 Docker Engine 默认不会向容器提供 `host.docker.internal`。应在
**Nginx Proxy Manager 自己的 Compose 服务**中加入映射，而不是加到 1Panel：

```yaml
services:
  nginx-proxy-manager:
    extra_hosts:
      - "host.docker.internal:host-gateway"
```

在 NPM 的 Compose 目录重建该服务后，反向代理上游可填写
`http://host.docker.internal:18080`。可用下面的命令检查解析结果：

```bash
docker exec nginx-proxy-manager getent hosts host.docker.internal
```

这个配置只是给 Docker 宿主网关提供稳定主机名，不会新增网络路由，也无法访问
只监听宿主机回环地址的服务。如果 fnOS 的 Docker 版本不支持 `host-gateway`，
或者防火墙阻止访问解析出的网关，则继续使用已经验证可用的 `1panel-network`
网关地址，例如 `172.27.0.1`；无需为此修改 Docker Daemon。

## fnOS 应用识别

`compose.yaml` 已包含 WatchCow 标签。容器启动后，WatchCow 会读取 `.env` 中的
端口和安全入口，并从
`http://127.0.0.1:<PANEL_PORT>/public/favicon.png` 获取 1Panel 图标，生成名为
`1Panel 2` 的 fnOS 应用入口，不需要额外的占位容器或应用封装。

WatchCow 属于容器发现方式，不等同于飞牛官方应用包。仓库同时提供实验性的
`packaging/fnos/onepanel-v2` 原生包源码，使用官方 `docker-project` 资源、桌面
入口和生命周期脚本。两种方式不要同时部署。

原生包会把数据放入 fnOS 管理的 `TRIM_PKGVAR`，而不是本页指定的数据目录。
详细差异和构建方法参见[fnOS 原生应用兼容说明](docs/FNOS_APP.zh-CN.md)。

## 常用命令

```bash
docker inspect --format '{{.State.Health.Status}}' 1panel-v2
docker exec 1panel-v2 1panel version
docker exec 1panel-v2 1pctl user-info
docker exec 1panel-v2 docker version
docker compose logs -f 1panel
```

## 升级

升级前备份整个 `PANEL_DATA_DIR`，然后修改 `.env` 中的 `IMAGE_TAG`：

```bash
docker compose pull
docker compose up -d
docker compose ps
```

生产环境应使用 `v2.2.3-r2` 这类不可变标签。不要使用 1Panel 页面中的在线升级；
镜像负责程序版本，数据目录负责持久化状态。

首次启动成功后，修改 `.env` 中的 `PANEL_PASSWORD` 不会重置已有管理员密码。

## 本地构建与验证

```bash
docker buildx build \
  --load \
  --platform linux/amd64 \
  --build-arg PANEL_VERSION=v2.2.3 \
  --tag 1panel-fnos:v2.2.3-dev .

bash scripts/validate.sh
bash scripts/smoke-test.sh 1panel-fnos:v2.2.3-dev
```

Windows Docker Desktop 测试时使用：

```bash
docker compose -f compose.yaml -f compose.local.yaml up -d
```

飞牛生产环境不要使用 `compose.local.yaml`。

## 主要配置项

| 变量 | 默认值 | 用途 |
| --- | --- | --- |
| `PANEL_DATA_DIR` | `/opt/1panel` | 唯一持久化目录，必须以 `/1panel` 结尾 |
| `PANEL_PORT` | `18080` | 面板端口 |
| `PANEL_ENTRANCE` | `panelEntrance` | 首次初始化安全入口 |
| `PANEL_USERNAME` | `panelAdmin` | 首次初始化管理员用户名 |
| `PANEL_PASSWORD` | 无 | 首次初始化密码，必填 |
| `PANEL_LANGUAGE` | `zh` | 界面语言 |
| `PANEL_EDITION` | `cn` | `cn` 或 `intl` 资源版本 |

## 已知限制

- 宿主机软件包管理、`systemd`、重启以及部分防火墙和工具箱功能与原生安装不完全一致；
- 文件管理只能访问明确挂载的目录，不能查看整个 fnOS 根文件系统；
- Docker Socket、host 网络、host PID 和特权模式使容器拥有宿主机级控制能力；
- 该镜像不由 1Panel 官方维护。

更多信息参见[架构说明](docs/ARCHITECTURE.md)、
[fnOS 原生应用兼容说明](docs/FNOS_APP.zh-CN.md)、[安全说明](SECURITY.md)和
[第三方声明](THIRD_PARTY_NOTICES.md)。

## 许可证

1Panel 与本项目均采用 GPL-3.0 许可证。
