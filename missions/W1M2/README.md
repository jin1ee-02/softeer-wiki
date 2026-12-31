# W1M2. VM에 MySQL 서버를 만들고 원격으로 다루기

Mac 안에 Ubuntu Server VM을 만들어 MySQL을 설치하고, Mac의 Jupyter Notebook에서 PyMySQL로 접속해 CRUD와 트랜잭션을 실습했다.

```
┌────────── Mac ──────────┐          ┌──── VM (Ubuntu Server) ────┐
│ 터미널 ──── SSH (22) ────┼────────▶ │ 리눅스 관리                │
│ DBeaver ─── 3306 ───────┼────────▶ │ MySQL Server 8.4           │
│ Jupyter ─── 3306 ───────┼────────▶ │  └─ softeer DB             │
└─────────────────────────┘          └────────────────────────────┘
```

| 파일 | 내용 |
|---|---|
| `W1M2.ipynb` | CRUD, 트랜잭션, SQL Injection 실습 |
| `.env.example` | 비밀번호를 뺀 접속 정보 예시 |

## 1. VM 환경 정보

| 항목 | 값 | 확인 명령어 |
|---|---|---|
| 가상화 도구 | UTM (QEMU 10.0, ARM64) | |
| OS | Ubuntu 26.04.1 LTS (Resolute Raccoon) | `cat /etc/os-release` |
| CPU | 2 vCPU | `nproc` |
| 메모리 | 4GB 할당, OS 인식 3.3GiB | `free -h` |
| 디스크 | 20GB 할당, 루트(`/`) 9.8GB 중 3.8GB 사용 | `df -h` |
| IP 주소 | 192.168.64.2/24 (`enp0s1`, DHCP) | `ip addr` |

루트가 20GB보다 작은 것은 Ubuntu 설치 프로그램이 LVM의 일부를 여유 공간으로 남겨 두기 때문이다.

## 2. 네트워크 구성

**UTM 공유 네트워크(NAT)** 를 사용했다. 호스트(macOS)가 가상 네트워크 `192.168.64.0/24`를 만들고, NAT를 수행해 VM을 외부 네트워크에 연결한다.

```
인터넷 ◀─ 공유기 ◀─ (NAT) ─ Mac [192.168.64.1] ◀─ 바로 접속 ─▶ VM [192.168.64.2]
```

### 고른 이유

- VM에서 인터넷을 쓸 수 있어 `apt`로 MySQL을 설치할 수 있다.
- 호스트가 VM과 같은 가상 네트워크에 있어, 포트포워딩 없이 VM의 IP로 바로 접속할 수 있다.
- 같은 Wi-Fi의 다른 기기에 VM이 노출되지 않는다.

### 다른 모드와 비교

| 모드 | VM → 인터넷 | 호스트 → VM | 다른 기기 → VM |
|---|---|---|---|
| NAT + 포트포워딩 | 가능 | 포트포워딩 필요 | 설정에 따라 가능 |
| **UTM 공유 네트워크** | 가능 | 바로 가능 | 불가 |
| 브리지 | 가능 | 바로 가능 | 가능 |
| Host-only | 불가 | 바로 가능 | 불가 |

단점은 호스트가 아닌 컴퓨터에서 접속할 수 없고, DHCP라 VM의 IP가 바뀔 수 있다는 것이다.

## 3. MySQL 설치와 설정

### 버전

```
$ mysql --version
mysql  Ver 8.4.13-0ubuntu0.26.04.1 for Linux on aarch64 ((Ubuntu))
```

### 사용한 명령어

VM 접속과 설치

```bash
ssh jaejin@192.168.64.2

sudo apt update
sudo apt install -y mysql-server
systemctl status mysql
```

DB와 사용자 만들기 (`sudo mysql`로 접속한 뒤)

```sql
CREATE DATABASE softeer CHARACTER SET utf8mb4;
CREATE USER 'softeer_user'@'192.168.64.%' IDENTIFIED BY '비밀번호';
GRANT ALL PRIVILEGES ON softeer.* TO 'softeer_user'@'192.168.64.%';
```

원격 접속 허용

```bash
sudo nano /etc/mysql/mysql.conf.d/mysqld.cnf   # bind-address = 0.0.0.0
sudo systemctl restart mysql
sudo ss -tlnp | grep 3306
```

### 설정 확인

3306 포트가 모든 주소에서 대기 중이다.

```
LISTEN 0      151          0.0.0.0:3306       0.0.0.0:*    users:(("mysqld",pid=7100,fd=21))
```

`softeer_user`는 `softeer` DB에만 권한이 있다. `USAGE`는 권한이 없다는 뜻이다.

```
GRANT USAGE ON *.* TO `softeer_user`@`192.168.64.%`
GRANT ALL PRIVILEGES ON `softeer`.* TO `softeer_user`@`192.168.64.%`
```

`root`는 `localhost` 계정만 있어 원격으로 접속할 수 없다.

```
+------------------+--------------+
| user             | host         |
+------------------+--------------+
| softeer_user     | 192.168.64.% |
| debian-sys-maint | localhost    |
| mysql.infoschema | localhost    |
| mysql.session    | localhost    |
| mysql.sys        | localhost    |
| root             | localhost    |
+------------------+--------------+
```

## 4. 노트북 실행 방법

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install notebook "pymysql[rsa]" python-dotenv pandas

cp .env.example .env    # DB_PASSWORD를 실제 비밀번호로 바꾼다
jupyter notebook W1M2.ipynb
```

`.env`는 `.gitignore`에 넣어 저장소에 올라가지 않게 했다.

## 5. 겪었던 문제와 해결 방법

### DBeaver 접속 시 `Public Key Retrieval is not allowed`

- **원인**: MySQL 8.4의 기본 인증 방식(`caching_sha2_password`)은 비밀번호를 암호화할 때 서버의 공개키가 필요한데, 드라이버가 기본으로 키 요청을 막는다.
- **해결**: DBeaver 연결 설정의 드라이버 속성에서 `allowPublicKeyRetrieval`을 `true`로 바꿨다.

## 6. 팀 토의 내용

### 네트워크 모드

**Q. Windows와 Mac에 따라 네트워크 설정이 다른가?**

NAT, 브리지, Host-only라는 개념은 같다. 차이는 주로 운영체제보다 가상화 도구에서 생긴다. UTM 공유 네트워크는 호스트에서 VM의 IP로 바로 접속할 수 있지만, VirtualBox의 기본 NAT는 포트포워딩이 필요하다.

**Q. 왜 Host-only를 쓰지 않았나?**

Host-only에서는 VM이 인터넷에 연결되지 않는다. MySQL을 설치할 때뿐 아니라 나중에 버전을 올릴 때도 인터넷이 필요하다.

### 접속 권한

- `root`는 외부에서 접속하지 못하게 하고, 특정 계정(`softeer_user`)만 접속할 수 있게 했다. 필요한 만큼만 권한을 주는 **최소 권한 원칙**이다.
- `bind-address = 0.0.0.0`은 VM이 가진 모든 주소로 들어오는 연결을 받는다는 뜻이다. 누가 접속할 수 있는지는 계정의 host(`192.168.64.%`)로 제한한다.

### 삭제 방식: hard delete와 soft delete

| | Hard delete (물리 삭제) | Soft delete (논리 삭제) |
|---|---|---|
| 방법 | 테이블에서 행을 실제로 삭제 | 행은 두고 탈퇴 상태 컬럼으로 표시 |
| 장점 | 저장 공간을 차지하지 않음 | 나중에 복원할 수 있음 |
| 단점 | 백업이 없으면 복원하기 어려움 | 저장 공간 등의 비용이 듦 |

정답은 없으며, 복원 가능성과 비용 사이의 트레이드오프를 보고 고른다. 이번 과제의 노트북에서는 주문을 먼저 지우는 hard delete로 구현했다.

### DB를 어디에 올릴까: VM, 컨테이너, 관리형 서비스

| 상황 | 선택 | 이유 |
|---|---|---|
| 일반적인 운영 서비스, 작은 팀 | 관리형 | DB 전담 인력 없이도 백업과 복구가 된다. |
| 내 PC 개발, 자동 테스트 | 컨테이너 | 금방 만들고 지울 수 있고, 팀원 환경이 똑같아진다. |
| 규정상 클라우드 불가, 특수한 설정 필요 | VM이나 물리 서버 | OS까지 직접 제어할 수 있다. |
| DB 전담팀이 있는 대규모 서비스 | VM 또는 관리형 | 직접 운영하는 편이 쌀 수도 있어 비교가 필요하다. |

## 7. 보너스

### SQL Injection

`W1M2.ipynb`의 7번에서 재현했다. 이메일 입력값으로 `' OR '1'='1`을 넣었을 때의 결과다.

| 방법 | 결과 |
|---|---|
| f-string으로 SQL 조립 | 조건이 항상 참이 되어 회원 5명이 모두 조회됨 |
| 파라미터 바인딩 | 입력값 전체가 문자열 하나로 처리되어 0건 |

### 재부팅 후 자동 시작

부팅할 때 시작되도록 설정되어 있는지 확인하고, `sudo reboot`로 VM을 재부팅한 뒤 VM과 MySQL이 켜진 시각을 비교했다.

```
$ systemctl is-enabled mysql
enabled

$ uptime -s
2026-12-31 06:01:31

$ systemctl show mysql -p ActiveEnterTimestamp
ActiveEnterTimestamp=Thu 2026-12-31 06:01:36 UTC
```

VM이 켜지고 5초 뒤에 MySQL이 시작되었다. 부팅하면서 자동으로 켜진 것이다.

### 백업과 복원

`softeer` DB를 파일로 백업하고 새 DB `softeer_restore`에 복원했다.

```bash
sudo mysqldump --single-transaction softeer > softeer_backup.sql
sudo mysql -e "CREATE DATABASE softeer_restore CHARACTER SET utf8mb4"
sudo mysql softeer_restore < softeer_backup.sql
```

`--single-transaction`은 한 시점의 데이터를 기준으로 백업하는 옵션이다. 테이블을 잠그지 않아 백업하는 동안에도 DB를 쓸 수 있다.

두 DB의 행 수가 같은 것을 확인했다.

| 테이블 | `softeer` | `softeer_restore` |
|---|---|---|
| `member` | 5 | 5 |
| `orders` | 8 | 8 |
