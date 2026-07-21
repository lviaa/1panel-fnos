# fnOS 原生应用兼容

本项目提供两种互不混用的 fnOS 集成方式。

## 方式一：Compose + WatchCow

仓库根目录的 `compose.yaml` 面向手动部署。它允许自定义数据目录，并通过
WatchCow 标签把容器暴露为 fnOS 应用。这是目前已完成本地运行验证的推荐方式。

该方式不属于飞牛官方应用包模型，fnOS 应用中心不会接管容器的安装、升级和
卸载生命周期。

## 方式二：fnOS `.fpk`

`packaging/fnos/onepanel-v2` 是根据飞牛官方 Docker 应用规范制作的原生应用包
源码。它包含：

```text
onepanel-v2/
├── app/docker/docker-compose.yaml
├── app/ui/config
├── cmd/install_init
├── cmd/install_callback
├── cmd/main
├── config/privilege
├── config/resource
├── wizard/install
├── manifest
├── ICON.PNG
└── ICON_256.PNG
```

这条路线由 fnOS 提供：

- 应用中心的安装、启动、停止和状态显示；
- fnOS 桌面入口；
- `manifest.service_port` 端口检查；
- 由 `config/resource` 声明的 Docker Compose 项目；
- 安装向导中的管理员用户名和密码输入。

包内 Compose 使用飞牛提供的路径变量：

```text
TRIM_PKGETC/panel.env   -> 安装配置
TRIM_PKGVAR/1panel     -> 持久化数据
TRIM_SERVICE_PORT      -> 面板端口
```

它不会依赖 WatchCow 标签，也不会硬编码 `/vol1`。这是官方应用模型要求的路径
所有权边界。

## 构建 `.fpk`

从[飞牛官方 fnpack 文档](https://developer.fnnas.com/docs/cli/fnpack/)下载对应
平台的 `fnpack` 1.2.3，然后在仓库根目录执行：

```bash
fnpack build --directory packaging/fnos/onepanel-v2
```

生成的 `onepanel-v2.fpk` 不纳入 Git。安装前应先确认包内镜像标签已经发布到
GHCR。

## 当前固定项

原生包中的服务端口固定为 `18080`，安全入口固定为 `panelEntrance`。这是为了让
`manifest`、桌面入口和容器配置始终一致。管理员用户名和密码在安装向导中填写。

原生包数据由 fnOS 放在应用运行数据目录，不使用手动 Compose 方案的
`/path/to/docker/data/1panel` 占位路径。如果需要指定这个可见目录，请先替换为
自己的绝对路径，再使用仓库根目录的两文件 Compose 方案。

## 验证边界

当前已完成 `fnpack build`、JSON、Shell 和 Compose 渲染检查；尚未在真实 fnOS
上安装 `.fpk`。在完成设备安装、启动、桌面入口、停止、重启和卸载保留数据测试
前，该适配层标记为实验性。

官方参考：

- [Docker 应用案例](https://developer.fnnas.com/docs/examples/docker/)
- [环境变量](https://developer.fnnas.com/docs/core-concepts/environment-variables/)
- [应用资源](https://developer.fnnas.com/docs/core-concepts/resource/)
- [应用入口](https://developer.fnnas.com/docs/core-concepts/app-entry/)
- [用户向导](https://developer.fnnas.com/docs/core-concepts/wizard/)
