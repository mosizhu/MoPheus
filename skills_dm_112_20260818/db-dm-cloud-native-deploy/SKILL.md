---


name: "db-dm-cloud-native-deploy"
description: "达梦云原生部署方案技能（只读方案）。核心能力：生成K8s容器化部署方案、DSC集群容器化、多机房容灾部署建议。适用场景：K8s容器化部署规划、DSC on K8s、多机房容灾。禁用场景：不实际部署、不修改配置，仅产出方案与步骤。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 云原生部署方案

生成达梦数据库K8s容器化部署方案、DSC集群容器化方案与多机房容灾部署建议。

## 核心能力
- K8s容器化部署方案（StatefulSet + PV/PVC）
- DSC集群容器化部署（共享存储）
- 多机房容灾部署建议
- 资源规划与网络配置

## 适用场景
- K8s容器化部署规划
- DSC集群容器化
- 多机房容灾架构设计
- 云环境达梦部署

## 禁用场景
- 不实际部署
- 不修改配置
- 不执行K8s命令
- 仅产出方案与步骤

## 识别/检查规则
1. 资源规划：CPU/内存/存储需求评估
2. 存储方案：共享存储(ASM)或本地存储选型
3. 网络方案：Service/Ingress配置
4. 容灾方案：多机房数据守护容器化

## 操作模板

```
-- ========== 1. 资源规划参考 ==========
-- 查询当前实例资源使用
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MEMORY_POOL','BUFFER','MAX_SESSIONS','WORK_THREAD_THREADS');

-- ========== 2. K8s部署方案 ==========
-- 2.1 StatefulSet YAML模板
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: dm-database
spec:
  serviceName: dm-database-headless
  replicas: 1
  template:
    spec:
      containers:
      - name: dm
        image: dm:8.1.x
        ports:
        - containerPort: 5236
        resources:
          requests:
            cpu: "4"
            memory: "8Gi"
          limits:
            cpu: "8"
            memory: "16Gi"
        volumeMounts:
        - name: data
          mountPath: /opt/dmdbms/data
        - name: arch
          mountPath: /opt/dmdbms/arch
  volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      accessModes: ["ReadWriteOnce"]
      storageClassName: fast-ssd
      resources:
        requests:
          storage: 500Gi

-- 2.2 Service
apiVersion: v1
kind: Service
metadata:
  name: dm-database
spec:
  ports:
  - port: 5236
    targetPort: 5236
  selector:
    app: dm-database

-- ========== 3. DSC集群容器化 ==========
-- DSC需共享存储ASM，建议使用:
-- - 每个DSC节点一个Pod
-- - 共享存储使用共享PVC或ASM设备
-- - 投票盘通过ConfigMap或共享PVC
-- - dm.ini/dmmal.ini通过ConfigMap注入

-- ========== 4. 多机房容灾 ==========
-- 方案A: 数据守护容器化（主备）
-- - 主库Pod在机房A
-- - 备库Pod在机房B
-- - dmwatcher通过Sidecar部署
-- - 跨机房网络需保证MAL链路通畅
-- 方案B: DSC跨机房
-- - DSC节点跨机房部署
-- - 共享存储跨机房映射
-- - 需要低延迟存储网络
```

## 输出格式
- 资源规划：CPU/内存/存储建议值
- 部署方案：StatefulSet YAML + Service YAML
- 存储方案：PVC配置
- 容灾建议：数据守护/DSC方案

## 异常处理
- 共享存储不支持 -> 使用本地存储+数据守护替代DSC
- 跨机房网络延迟高 -> 使用异步数据守护模式
- K8s版本不兼容 -> 确认K8s版本兼容达梦容器镜像
- 资源不足 -> 根据实际负载调整resource limits
