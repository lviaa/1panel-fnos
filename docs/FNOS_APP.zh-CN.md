# fnOS 原生应用安装

本项目提供两种互不混用的 fnOS 集成方式。

## 与 Compose + WatchCow 的区别

仓库根目录的 `compose.yaml` 面向手动部署。它允许自定义数据目录，并通过
WatchCow 标签把容器暴露为 fnOS 应用。这是目前已完成本地运行验证的推荐方式。

该方式不属于飞牛官方应用包模型，fnOS 应用中心不会接管容器的安装、升级和
卸载生命周期。

## 原生 `.fpk` 包

`packaging/fnos/onepanel-v2` 是根据飞牛官方 Docker 应用规范制作的原生应用包
源码。它包含：

```text
onepanel-v2/
├── app/docker/docker-compose.yaml
├── app/ui/config
├── cmd/install_init
├── cmd/install_callback
├── cmd/upgrade_init
├── cmd/upgrade_callback
├── cmd/uninstall_init
├── cmd/uninstall_callback
├── cmd/main
├── config/privilege
├── config/resource
├── wizard/install
├── wizard/uninstall
├── manifest
├── ICON.PNG
└── ICON_256.PNG
```

这条路线由 fnOS 提供：

- 应用中心的安装、启动、停止和状态显示；
- fnOS 桌面入口；
- `manifest.service_port` 端口检查；
- 由 `config/resource` 声明的 Docker Compose 项目；
- 安装向导中的管理员用户名和密码输入；
- 升级前后的数据与配置检查；
- 卸载时选择保留或永久删除应用数据。

包内 Compose 使用飞牛提供的路径变量：

```text
TRIM_PKGETC/panel.env   -> 安装配置
TRIM_PKGVAR/1panel     -> 持久化数据
TRIM_SERVICE_PORT      -> 面板端口
```

它不会依赖 WatchCow 标签，也不会硬编码 `/vol1`。这是官方应用模型要求的路径
所有权边界。原生包版本与引用的镜像修订号统一为 `2.2.3-r2`。

## 构建并安装

从[飞牛官方 fnpack 文档](https://developer.fnnas.com/docs/cli/fnpack/)下载对应
平台的 `fnpack` 1.2.3，然后在仓库根目录执行：

```bash
fnpack build --directory packaging/fnos/onepanel-v2
```

生成的 `onepanel-v2.fpk` 不纳入 Git。安装前应先确认包内镜像标签已经发布到
GHCR。

随后在 fnOS 应用中心选择本地或手动安装，上传 `onepanel-v2.fpk`，按照安装
向导填写管理员用户名和密码。安装完成后可以从 fnOS 桌面打开 1Panel，也可以
直接访问：

```text
http://飞牛IP:18080/panelv2
```

如果重新安装时复用了以前保留的数据，1Panel 数据库中的原有账号密码继续生效，
安装向导填写的新值不会重置已有账号。

不要同时保留相同端口的手动 Compose 部署。安装前可用下面的命令检查端口是否
已被占用：

```bash
docker ps --format '{{.Names}}\t{{.Ports}}' | grep 18080
```

## 当前固定项

原生包中的服务端口固定为 `18080`，安全入口固定为 `panelv2`。这是为了让
`manifest`、桌面入口和容器配置始终一致。管理员用户名和密码在安装向导中填写。

原生包数据由 fnOS 放在应用运行数据目录，不使用手动 Compose 方案的
`/path/to/docker/data/1panel` 占位路径。如果需要指定这个可见目录，请先替换为
自己的绝对路径，再使用仓库根目录的两文件 Compose 方案。

## 升级

1. 备份 fnOS 管理的应用数据；
2. 更新 `app/docker/docker-compose.yaml` 中的镜像标签；
3. 提升 `manifest` 中的应用版本；
4. 重新构建 `.fpk`，通过 fnOS 应用中心执行升级；
5. 检查桌面入口、容器状态和原有数据。

不要在 1Panel 页面中执行在线升级。程序版本由 `.fpk` 引用的容器镜像负责，
持久化状态由 `TRIM_PKGVAR/1panel` 负责。
升级前后的脚本会检查数据目录和初始化配置是否存在，并把配置文件权限恢复为
`0600`；检查失败时会停止升级并向应用中心返回错误。

## 卸载

通过 fnOS 应用中心卸载原生应用时，卸载向导默认保留
`TRIM_PKGVAR/1panel`，便于重新安装后继续使用。只有主动选择“永久删除数据”时，
脚本才会在严格校验路径后删除这个准确的子目录，不会删除 `TRIM_PKGVAR` 父目录。
完整的应用中心卸载流程仍需真机验证，卸载前必须备份数据。

## 验证边界

当前已完成 `fnpack build`、JSON、Shell、生命周期脚本和 Compose 渲染检查；
尚未在真实 fnOS 上完成安装、桌面启动、停止、重启、升级和卸载测试。在这些步骤
全部通过前，原生应用仍标记为实验性；生产环境优先使用根目录的 Compose 方案。
`os_min_version` 暂时不填写，等真机测试确定最低支持版本后再设置，避免用猜测值
错误拦截或放行安装。

官方参考：

- [Docker 应用案例](https://developer.fnnas.com/docs/examples/docker/)
- [环境变量](https://developer.fnnas.com/docs/core-concepts/environment-variables/)
- [应用资源](https://developer.fnnas.com/docs/core-concepts/resource/)
- [应用入口](https://developer.fnnas.com/docs/core-concepts/app-entry/)
- [用户向导](https://developer.fnnas.com/docs/core-concepts/wizard/)
