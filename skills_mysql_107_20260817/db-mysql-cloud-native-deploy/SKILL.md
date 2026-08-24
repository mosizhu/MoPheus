---
name: "db-mysql-cloud-native-deploy"
description: "MySQL云原生部署方案设计技能（只读方案）。核心能力：Kubernetes Operator部署方案（MySQL Operator/Percona Operator）、StatefulSet配置、容器化最佳实践、Sidecar监控模式、MySQL Router on K8s、云原生备份恢复自动化、多机房容灾拓扑。适用场景：MySQL容器化部署规划、K8s上的InnoDB Cluster部署、云迁移方案设计、云原生高可用架构规划。禁用场景：不实际部署K8s资源、不修改现有实例配置、仅产出部署方案与配置清单。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "deploy_target"
    type: "string"
    required: true
    default: ""
    desc: "部署目标：k8s（Kubernetes）/ cloud_aws / cloud_aliyun / cloud_huawei / hybrid"
  - name: "cluster_type"
    type: "string"
    required: false
    default: "innodb_cluster"
    desc: "集群类型：innodb_cluster（MGR+Router）/ mgr / master_slave / single"
  - name: "ha_requirement"
    type: "string"
    required: false
    default: "99.95%"
    desc: "高可用要求（如99.95%/99.99%）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 云原生部署方案设计

> 设计MySQL在Kubernetes和云平台上的部署方案，覆盖Operator模式、容器化最佳实践、Sidecar监控、云原生备份恢复与多机房容灾拓扑。

## 核心能力
- Kubernetes Operator部署方案（MySQL Operator / Percona Operator）
- StatefulSet配置与存储规划
- 容器化最佳实践（镜像策略、资源限制、健康检查、优雅终止）
- Sidecar监控模式（mysqld_exporter + Prometheus + Grafana）
- MySQL Router on Kubernetes（读写分离路由）
- 云原生备份恢复自动化（Velero / S3 / CSI快照）
- 多机房容灾拓扑设计

## 适用场景
- MySQL容器化部署规划
- K8s上的InnoDB Cluster部署
- 云迁移方案设计
- 云原生高可用架构规划
- 容器化MySQL监控方案

## 禁用场景 / 安全边界
- 不实际部署K8s资源
- 不修改现有实例配置
- 仅产出部署方案与配置清单
- 不涉及具体云厂商API调用

## 部署方案选型矩阵

| 场景 | 推荐方案 | 高可用 | 适用规模 | 复杂度 |
|------|----------|--------|----------|--------|
| 开发/测试 | StatefulSet + 单实例 | 无 | 小型 | 低 |
| 生产-中小型 | MySQL Operator + MGR(3节点) | 99.95% | 中型 | 中 |
| 生产-大型 | Percona Operator + MGR + ProxySQL | 99.99% | 大型 | 高 |
| 多机房容灾 | 双K8s集群 + 异步复制 | 99.99% | 超大型 | 高 |
| 云托管 | RDS/Aurora/PolarDB | 99.95%+ | 任意 | 低 |

## 1. Kubernetes Operator部署方案

### MySQL Operator（官方）
```yaml
# MySQL InnoDB Cluster on Kubernetes
# 埍名空间
apiVersion: v1
kind: Namespace
metadata:
  name: mysql-cluster
---
# MySQL Operator 部署
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mysql-operator
  namespace: mysql-operator
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mysql-operator
  template:
    spec:
      containers:
      - name: mysql-operator
        image: mysql/mysql-operator:8.4.0
        env:
        - name: MYSQL_OPERATOR_NAMESPACE
          valueFrom:
            fieldRef:
              fieldPath: metadata.namespace
---
# InnoDB Cluster CRD
apiVersion: mysql.oracle.com/v2
kind: InnoDBCluster
metadata:
  name: mycluster
  namespace: mysql-cluster
spec:
  instances: 3                    # MGR节点数
  router:
    instances: 2                  # MySQL Router实例数
  version: "8.4.0"               # MySQL版本
  secretName: mysql-secret        # 包含root密码
  dataVolumeClaimTemplate:
    storageClassName: fast-ssd
    accessModes: ["ReadWriteOnce"]
    resources:
      requests:
        storage: 500Gi
  mySQLConfig:
    mysql.cnf: |
      [mysqld]
      innodb_buffer_pool_size = 8G
      innodb_log_file_size = 1G
      max_connections = 500
      binlog_expire_logs_seconds = 604800
      enforce_gtid_consistency = ON
      gtid_mode = ON
  podSpec:
    affinity:
      podAntiAffinity:
        requiredDuringSchedulingIgnoredDuringExecution:
        - labelSelector:
            matchLabels:
              app.kubernetes.io/instance: mycluster
          topologyKey: kubernetes.io/hostname
    resources:
      requests:
        memory: 16Gi
        cpu: 4
      limits:
        memory: 16Gi
        cpu: 8
```

### Percona Operator
```yaml
# Percona XtraDB Cluster on Kubernetes
apiVersion: pxc.percona.com/v1
kind: PerconaXtraDBCluster
metadata:
  name: pxc-cluster
  namespace: mysql-cluster
spec:
  crVersion: "1.15.0"
  secretsName: pxc-secret
  allowUnsafeConfigurations: false
  pxc:
    size: 3                        # PXC节点数
    image: percona/percona-xtradb-cluster:8.4.0
    resources:
      requests:
        memory: 8G
        cpu: 2
      limits:
        memory: 16G
        cpu: 4
    volumeSpec:
      persistentVolumeClaim:
        storageClassName: fast-ssd
        accessModes: ["ReadWriteOnce"]
        resources:
          requests:
            storage: 500Gi
    configuration: |
      [mysqld]
      innodb_buffer_pool_size = 8G
      wsrep_provider_options = "gcache.size=2G;gcache.recover=yes"
  proxy:
    haproxy:
      enabled: true
      size: 2
      image: percona/percona-haproxy:2.8
  backup:
    image: percona/percona-xtradb-cluster-operator:1.15.0-backup
    schedule:
      - name: daily-backup
        schedule: "0 2 * * *"
        keep: 7
        storageName: s3-backup
```

## 2. StatefulSet配置最佳实践
```yaml
# MySQL StatefulSet（非Operator模式）
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: mysql
  namespace: mysql-cluster
spec:
  serviceName: mysql-headless
  replicas: 3
  selector:
    matchLabels:
      app: mysql
  template:
    metadata:
      labels:
        app: mysql
    spec:
      terminationGracePeriodSeconds: 60  # 优雅终止60秒
      affinity:
        podAntiAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
          - weight: 100
            podAffinityTerm:
              labelSelector:
                matchLabels:
                  app: mysql
              topologyKey: kubernetes.io/hostname
      initContainers:
      - name: init-mysql      # 初始化配置
        image: mysql:8.4.0
        command: ["/bin/bash", "-c"]
        args:
        - |
          # 根据Pod序号生成server-id和配置
          ordinal=$(echo $HOSTNAME | rev | cut -d- -f1)
          cat > /etc/mysql/conf.d/server-id.cnf <<EOF
          [mysqld]
          server-id=$((100 + ordinal))
          gtid_mode=ON
          enforce_gtid_consistency=ON
          EOF
      containers:
      - name: mysql
        image: mysql:8.4.0
        resources:
          requests:
            memory: "8Gi"
            cpu: "2"
          limits:
            memory: "8Gi"
            cpu: "4"
        env:
        - name: MYSQL_ROOT_PASSWORD
          valueFrom:
            secretKeyRef:
              name: mysql-secret
              key: root-password
        ports:
        - containerPort: 3306
          name: mysql
        - containerPort: 33060
          name: mysqlx
        livenessProbe:
          exec:
            command: ["mysqladmin", "ping", "-h", "localhost"]
          initialDelaySeconds: 30
          periodSeconds: 10
          timeoutSeconds: 5
        readinessProbe:
          exec:
            command: ["mysql", "-h", "127.0.0.1", "-e", "SELECT 1"]
          initialDelaySeconds: 10
          periodSeconds: 5
        lifecycle:
          preStop:
            exec:
              command: ["mysqladmin", "shutdown", "-h", "localhost"]
        volumeMounts:
        - name: data
          mountPath: /var/lib/mysql
        - name: config
          mountPath: /etc/mysql/conf.d
      - name: mysqld-exporter    # Sidecar监控
        image: prom/mysqld-exporter:latest
        env:
        - name: DATA_SOURCE_NAME
          value: "exporter:password@(localhost:3306)/"
        ports:
        - containerPort: 9104
          name: metrics
  volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      storageClassName: fast-ssd
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 500Gi
---
# Headless Service（用于StatefulSet标识）
apiVersion: v1
kind: Service
metadata:
  name: mysql-headless
  namespace: mysql-cluster
spec:
  clusterIP: None
  selector:
    app: mysql
  ports:
  - port: 3306
    name: mysql
---
# Client Service（用于读写分离）
apiVersion: v1
kind: Service
metadata:
  name: mysql-read
  namespace: mysql-cluster
spec:
  selector:
    app: mysql
  ports:
  - port: 3306
    name: mysql
```

## 3. 容器化最佳实践

| 维度 | 建议 | 理由 |
|------|------|------|
| 镜像版本 | 固定到minor版本（8.4.0而非8.4） | 避免意外升级 |
| 资源限制 | memory request=limit | 避免OOM Kill导致不一致 |
| 存储类 | 使用fast-ssd StorageClass | MySQL需要低延迟存储 |
| 优雅终止 | terminationGracePeriodSeconds=60 | 确保InnoDB正常刷盘 |
| 健康检查 | liveness+readiness双探针 | 区分存活与就绪状态 |
| 配置管理 | ConfigMap + Secret分离 | 配置与敏感信息隔离 |
| 日志收集 | Sidecar或Filebeat | 容器化日志统一收集 |
| 反亲和性 | Pod反亲和到不同节点 | 避免单节点故障导致多副本丢失 |

## 4. 云原生备份恢复方案
```yaml
# 定时备份CronJob
apiVersion: batch/v1
kind: CronJob
metadata:
  name: mysql-backup
  namespace: mysql-cluster
spec:
  schedule: "0 2 * * *"          # 每天凌晨2点
  jobTemplate:
    spec:
      template:
        spec:
          restartPolicy: OnFailure
          containers:
          - name: xtrabackup
            image: percona/percona-xtrabackup:8.0.35
            command: ["/bin/bash", "-c"]
            args:
            - |
              xtrabackup --backup \
                --host=mysql-0.mysql-headless \
                --user=root \
                --password=$MYSQL_ROOT_PASSWORD \
                --stream=xbstream \
                --compress | \
                aws s3 cp - s3://mysql-backups/$(date +%Y%m%d)/full.xbstream
            env:
            - name: MYSQL_ROOT_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: mysql-secret
                  key: root-password
```

## 5. 多机房容灾拓扑

| 模式 | 架构 | RPO | RTO | 适用场景 |
|------|------|-----|-----|----------|
| 同城双活 | 双K8s集群+MGR同步 | 0 | <30s | 核心业务 |
| 同城主备 | 双K8s集群+异步复制 | 秒级 | <5min | 一般业务 |
| 异地容灾 | 异地K8s集群+异步复制 | 分钟级 | <30min | 灾备 |
| 多云容灾 | AWS+阿里云K8s集群 | 分钟级 | <30min | 多云战略 |

## 输出格式
```
=== MySQL 云原生部署方案 ===
部署目标: Kubernetes (v1.28+)
集群类型: InnoDB Cluster (MGR 3节点 + MySQL Router 2实例)
MySQL版本: 8.4.0 LTS
存储: 500Gi fast-ssd (ReadWriteOnce)
资源规格: 每节点 4vCPU/16Gi memory
高可用: Pod反亲和 + MGR自动故障转移
监控: mysqld-exporter Sidecar + Prometheus + Grafana
备份: XtraBackup → S3, 每日全量, 保留7天
网络: Headless Service + ClusterIP Service
配置管理: ConfigMap (my.cnf) + Secret (密码)
```

## 异常处理
- 存储类不可用：提示创建fast-ssd StorageClass或使用现有高性能存储
- Pod无法调度：检查节点资源是否充足、反亲和规则是否过严
- MGR无法启动：检查网络策略是否放行33061端口（MGR通信）
- 备份失败：检查S3凭证权限、网络连通性、存储空间
