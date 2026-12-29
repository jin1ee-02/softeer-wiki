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
