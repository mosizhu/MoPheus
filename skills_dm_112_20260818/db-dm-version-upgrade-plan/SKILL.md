---


name: "db-dm-version-upgrade-plan"
description: "达梦版本升级与迁移策略顾问技能。覆盖DM7→DM8升级评估、Oracle兼容性检查、数据迁移方案、回滚预案，产出升级评估报告与执行runbook。禁用场景：本技能仅提供升级评估与迁移方案，不执行版本升级、数据迁移或回滚操作，不适用于紧急生产变更与在线热升级。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦版本升级与迁移策略

## 1. 升级评估输入

| 评估维度 | 检查项 | 参考标准 |
|----------|--------|----------|
| 当前版本 | DM版本号 | DM7/DM8 |
| 目标版本 | 大版本/小版本 | 不跨2个大版本 |
| 兼容模式 | Oracle/MySQL | COMPATIBLE_MODE |
| 部署模式 | 单实例/数据守护/DSC | 评估升级影响 |
| Oracle迁移 | 是否涉及Oracle迁移 | 评估迁移方案 |
| 业务SLA | 可用性要求 | 评估升级窗口 |

## 2. 版本兼容性检查

### 2.1 升级路径

| 升级路径 | 升级方式 | 预计时间 | 影响 | 回滚 |
|----------|----------|----------|------|------|
| 小版本升级 | 在线升级 | 30-60分钟 | 短暂停机 | 旧版本回退 |
| DM7→DM8 | 数据迁移 | 4-12小时 | 需停机 | 旧实例保留 |
| DM8小版本 | 在线升级 | 30分钟 | 短暂停机 | 自动回滚 |
| Oracle→DM8 | 逻辑迁移 | 8-48小时 | 需停机 | 旧库保留 |

### 2.2 兼容性检查项

| 检查类别 | 检查项 | 检查方法 |
|----------|--------|----------|
| SQL语法 | 语法差异 | 逐SQL验证 |
| PL/SQL | 存储过程/函数 | 编译验证 |
| 系统视图 | 视图变更 | 对比V$/DBA_视图 |
| 参数 | 废弃/新增参数 | 对比v$parameter |
| 数据类型 | 类型映射 | 检查列类型 |
| 字符集 | 编码兼容 | 检查charset |

### 2.3 兼容性检查SQL

```sql
-- 查询当前版本
SELECT * FROM v$version;
SELECT banner FROM v$version;

-- 查询兼容模式
SELECT name, value FROM v$parameter
WHERE name = 'COMPATIBLE_MODE';

-- 查询参数变化
SELECT name, value, type 
FROM v$parameter
WHERE name IN ('MEMORY_POOL','BUFFER','MAX_SESSIONS',
               'COMPATIBLE_MODE','PORT_NUM');

-- 检查存储过程编译状态
SELECT object_name, object_type, status
FROM dba_objects
WHERE object_type IN ('PROCEDURE','FUNCTION','PACKAGE','TRIGGER')
AND status != 'VALID';

-- 检查无效对象
SELECT object_name, object_type, owner
FROM dba_objects
WHERE status = 'INVALID';
```

## 3. Oracle兼容性检查

### 3.1 兼容特性矩阵

| Oracle特性 | DM7兼容性 | DM8兼容性 | 迁移风险 |
|-----------|----------|----------|----------|
| PL/SQL存储过程 | 85% | 95% | 低 |
| 触发器 | 80% | 95% | 低 |
| 序列(SEQUENCE) | 完全 | 完全 | 无 |
| 物化视图 | 兼容 | 增强 | 低 |
| 分区表 | 兼容 | 增强 | 低 |
| 闪回查询 | 兼容 | 增强 | 无 |
| 外部表 | 兼容 | 兼容 | 低 |
| 自定义类型 | 部分兼容 | 高度兼容 | 中 |
| DBMS包 | 常用兼容 | 增强兼容 | 中 |

### 3.2 迁移评估检查

| 检查项 | 检查方法 | 风险等级 | 说明 |
|--------|----------|----------|------|
| PL/SQL语法 | DM编译器验证 | 中 | 逐对象编译 |
| 自定义类型 | 类型映射检查 | 中 | 评估类型差异 |
| 系统函数 | 函数对比 | 低 | 少量差异 |
| 隐式转换 | 类型转换检查 | 中 | 达梦更严格 |
| 优化器行为 | 执行计划对比 | 高 | 优化器差异 |
| 字符集 | 编码兼容检查 | 中 | AL32UTF8→UTF8 |

## 4. 数据迁移方案

### 4.1 迁移方式对比

| 迁移方式 | 适用场景 | 耗时 | 数据一致性 | 回滚 |
|----------|----------|------|-----------|------|
| DTS工具 | Oracle→DM推荐 | 中 | 高 | 旧库保留 |
| 逻辑导出导入 | 跨版本升级 | 长 | 高 | 旧库保留 |
| 物理备份恢复 | DM同版本迁移 | 短 | 高 | 旧库保留 |
| dexp/dimp | 达梦逻辑迁移 | 中 | 高 | 旧库保留 |

### 4.2 DTS迁移方案

| 步骤 | 操作 | 说明 |
|------|------|------|
| 1 | 创建迁移项目 | DTS工具 |
| 2 | 源库连接(Oracle) | 检查连接 |
| 3 | 目标库连接(DM8) | 检查连接 |
| 4 | 对象迁移 | 表/视图/存储过程 |
| 5 | 数据迁移 | 全量+增量 |
| 6 | 数据校验 | 行数/内容校验 |
| 7 | 应用割接 | 切换连接 |

### 4.3 dexp/dimp迁移

```bash
# 导出(源库)
dexp SYSDBA/password@localhost:5236 \
  FILE=/backup/full.dmp \
  LOG=/backup/export.log \
  FULL=Y

# 导入(目标库)
dimp SYSDBA/password@localhost:5236 \
  FILE=/backup/full.dmp \
  LOG=/backup/import.log \
  FULL=Y
```

## 5. 升级执行方案

### 5.1 DM7→DM8升级流程

| 步骤 | 操作 | 影响 | 预计时间 |
|------|------|------|----------|
| 1 | 升级前备份 | 无 | 1-2小时 |
| 2 | 兼容性预检查 | 无 | 1小时 |
| 3 | 安装DM8 | 无 | 30分钟 |
| 4 | 数据迁移 | 需停机 | 4-8小时 |
| 5 | 对象验证 | 无 | 1小时 |
| 6 | 应用验证 | 无 | 1-2小时 |
| 7 | 性能基线 | 无 | 1小时 |

### 5.2 数据守护升级顺序

| 步骤 | 节点 | 操作 | 说明 |
|------|------|------|------|
| 1 | 备库 | 升级备库 | 先升级备库 |
| 2 | 主库 | 主备切换 | 备库变主 |
| 3 | 原主库 | 升级原主库 | 现为备库 |
| 4 | 验证 | 全链路验证 | 确认正常 |

## 6. 回滚方案

### 6.1 回滚策略

| 回滚类型 | 适用场景 | 回滚方式 | 数据影响 |
|----------|----------|----------|----------|
| 小版本回滚 | 在线升级异常 | 旧版本恢复 | 无 |
| 旧实例回滚 | DM7→DM8迁移 | 切回旧实例 | 迁移后数据丢失 |
| DTS反向 | Oracle→DM | DTS反向同步 | 数据需重新同步 |

### 6.2 回滚条件

- 升级后存储过程/函数编译失败
- 核心SQL执行报错
- 性能严重劣化（>50%）
- 数据一致性问题

## 7. 升级后验证

### 7.1 验证清单

| 验证项 | 验证方法 | 通过标准 |
|--------|----------|----------|
| 版本确认 | SELECT * FROM v$version; | DM8目标版本 |
| 兼容模式 | 查COMPATIBLE_MODE | Oracle模式(2) |
| 连接验证 | 应用连接测试 | 全部成功 |
| 对象状态 | 查无效对象 | 无INVALID |
| SQL执行 | 核心SQL执行 | 无报错 |
| 存储过程 | 编译验证 | 全部VALID |
| 性能基线 | 对比QPS/延迟 | 差异<10% |

### 7.2 性能验证

```sql
-- 版本确认
SELECT banner FROM v$version;

-- 对象编译状态
SELECT object_type, count(*) AS total,
       sum(CASE WHEN status='VALID' THEN 1 ELSE 0 END) AS valid,
       sum(CASE WHEN status='INVALID' THEN 1 ELSE 0 END) AS invalid
FROM dba_objects
GROUP BY object_type;

-- 性能基线
SELECT name, stat_value FROM v$sysstat
WHERE name IN ('execute_count','transaction_count');
```

## 8. 输出规范

升级方案包含：
1. **升级评估**：版本路径与兼容性检查结论
2. **Oracle兼容**：特性矩阵与迁移风险评估
3. **迁移方案**：DTS/dexp/dimp方式选择
4. **执行步骤**：升级流程与数据守护顺序
5. **回滚方案**：回滚条件与执行步骤
