# Solobell Forwarding

**同一条提醒可能同时引起横幅和角标变化。怎样只提醒一次，又不把消息内容带出去？**

这个 Swift 示例把问题拆成两步。先用虚构信号判断是否值得提醒，再从内存队列中取出一个来源代号。来源代号只有 `alpha` 和 `beta`，输出类型只有一个 `source` 字段。无需账号、手机、系统权限或云服务。

An offline Swift example of consent, source filtering, deduplication and expiry. All inputs are synthetic. The demo has no notification reader or network transport.

## 运行

使用 Swift 5.9 或更高版本。没有第三方依赖。进入本示例的目录（与本页同级的 `Package.swift` 所在处）后执行以下命令。

```sh
swift build
swift test
swift run forwarding-demo
```

示例使用固定的逻辑时间。第一列是步数，运行时无需等待。

```text
2  alpha badge 4 -> baseline
3  beta banner   -> filtered
4  alpha banner  -> queued
5  alpha badge 5 -> duplicate
6  output        -> alpha
7  alpha banner  -> queued
19 after expiry  -> empty
20 alpha banner  -> inactive
```

第 2 步只记住初始角标，避免把已有未读数当作新提醒。第 4 步的横幅已入队，第 5 步的角标增长与它来自同一来源，因而只输出一次。第 7 步的事件等到第 19 步已经过期。最后撤销配对，后续信号被拒绝。

## 一条信号的去向

```mermaid
flowchart TD
    A[虚构横幅或角标] --> B{已确认配对、已启动且来源被选中？}
    B -->|否| X[忽略]
    B -->|是| C{信号类型}
    C -->|横幅| E{同一来源仍在去重窗口内？}
    C -->|角标| D{已有基线且数值上升？}
    D -->|否| Y[只更新基线]
    D -->|是| E
    E -->|是| X
    E -->|否| F{队列有空位？}
    F -->|否| Z[拒绝新项]
    F -->|是| G[入队并记住入队时间]
    G --> H[取出时丢弃过期项]
    H --> I[有可用项时仅输出来源代号]
```

### 配对与控制

1. `offer` 创建一次性模拟邀请。新的邀请使旧邀请失效。只有当前实例持有的邀请能在 10 步内通过 `confirm`。
2. 使用 `select` 选择来源，显式调用 `start` 才能开始。停止选择某个来源会立即移除它的待发项、角标和去重记录。
3. `pause` 清空队列和观察记录，保留配对与选择。取消全部选择也会暂停。重新选定来源后要再次启动。
4. `revoke` 还会撤销邀请、配对和选择。暂停与撤销不依赖时间，也无法收回已经取出的结果。

### 时间与取舍

| 规则 | 示例设置 | 影响 |
| --- | --- | --- |
| 去重 | 同一来源距上次成功入队不足 3 步 | 不同来源互不影响。窗口内两次独立事件也可能被合并 |
| 顺序 | 最多 3 项，先进先出 | 满时返回 `full`，不覆盖旧项，不自动重试 |
| 过期 | 满 12 步即丢弃 | 调用带时间的方法时清理过期项 |
| 时钟 | 全部调用共用非递减步数 | 倒退的时间被拒绝，不影响已有状态 |

角标采样始终以最近一次有效采样为基线。即使队列已满，下一次也要再有增长才会产生新候选。上述数字仅用于演示，可在 `Policy` 中调整。

## 阅读代码

- [状态与决策](Sources/ForwardingLogic/Forwarder.swift)实现判断和内存队列。请在同一个串行上下文调用。
- [命令行示例](Sources/ForwardingDemo/main.swift)演示完整的输入和输出。
- [测试](Tests/ForwardingLogicTests/ForwardingTests.swift)覆盖邀请替换、撤销、时间边界、来源隔离、队列和输出字段。
- [隐私说明](PRIVACY.md)说明数据边界和提交问题时的注意事项。

这里只模拟进程内状态。没有跨设备认证、传输、持久化或送达保证。本示例不包含设备端应用、系统接口或服务端。

## 许可

本目录的示例代码、测试和文档采用 [Apache License 2.0](LICENSE)。此许可声明仅适用于本示例，不更改其他目录的授权。商标使用见许可第 6 条。
