# B3-1 · 내가 만든 웹사이트를 인터넷에 올려 누구나 쓰게 하기

AWS 서울 리전(`ap-northeast-2`)에 VPC와 퍼블릭 서브넷을 구성하고, EC2 한 대에 Nginx 웹 서비스를 배포했다. SSH 접속, 서버 내부 HTTP 응답, 인터넷 아웃바운드, 외부 HTTP 접속을 검증한 뒤 실습 리소스를 정리했다.

## 아키텍처 및 배포 구성

![서울 리전 EC2 웹 서비스 아키텍처](docs/architecture.png)

외부 PC의 요청은 Internet Gateway를 통해 VPC로 들어와 퍼블릭 서브넷에 있는 EC2에 도달한다. EC2에 연결된 보안 그룹이 HTTP를 허용하면 Nginx가 응답한다.

```text
외부 PC · GET /health · TCP 80
  → Internet Gateway
  → VPC 10.0.0.0/16 안의 퍼블릭 서브넷 10.0.1.0/24
  → EC2에 연결된 보안 그룹의 TCP 80 허용 규칙
  → 퍼블릭 IPv4가 할당된 EC2의 Nginx
  → HTTP 200 OK, 본문 OK
```

| 항목 | 실제 구성 |
| --- | --- |
| VPC | `vpc-01f01da35c5187a2c`, IPv4 CIDR `10.0.0.0/16` |
| 퍼블릭 서브넷 | `subnet-0720266e9aa28b613`, IPv4 CIDR `10.0.1.0/24`, 가용 영역 `ap-northeast-2a` |
| Internet Gateway | `igw-0cca6bf399521ba6f`를 실습 VPC에 연결 |
| 라우팅 테이블 | `b3-1-public-rt`를 실습 서브넷에 명시적으로 연결. VPC 내부용 `10.0.0.0/16 → local`과 인터넷용 `0.0.0.0/0 → Internet Gateway` 경로 구성 |
| EC2 | `b3-1-web` (`i-066bc5242f12b2ce8`), 프리 티어 사용 가능으로 표시된 `t3.micro` 1대, Amazon Linux 2023 x86_64, CPU 크레딧 모드 Standard |
| 퍼블릭 IPv4 | 시작 시 자동 할당. Elastic IP는 할당하지 않음 |
| EBS | 8 GiB gp3 루트 볼륨, 인스턴스 종료 시 삭제 설정 |
| 보안 그룹 | `b3-1-web-sg`, HTTP TCP 80과 SSH TCP 22만 인바운드 허용 |
| 웹 서버 | EC2 사용자 데이터로 [bootstrap.sh](bootstrap.sh)를 실행해 Nginx를 설치하고 `/`와 `/health` 구성 |

VPC는 실습 리소스의 네트워크 경계를 제공하고, 서브넷은 VPC 주소 범위 안에서 EC2가 배치될 구간을 정한다. 라우팅 테이블은 목적지별 다음 경로를 정하며, Internet Gateway는 VPC와 인터넷을 연결한다. 이번 서브넷의 기본 경로는 외부 클라이언트에 HTTP 응답을 돌려보내거나 EC2에서 패키지를 내려받을 때 인터넷 방향의 트래픽을 게이트웨이로 보낸다.

## 보안 그룹과 IAM

### 인바운드 허용 및 차단 기준

| 트래픽 | 처리 기준 | 근거 |
| --- | --- | --- |
| HTTP TCP 80 | `0.0.0.0/0`에서 허용 | 외부 사용자가 웹 서비스에 접속할 수 있어야 한다. |
| SSH TCP 22 | 실습 PC의 공인 IPv4 `/32`에서만 허용 | 관리 작업은 실습 PC에서 수행한다. 다른 출발지의 SSH 요청은 허용 규칙이 없어 차단된다. |
| 그 외 인바운드 | 허용 규칙 없음 | 실습에 필요한 인바운드를 TCP 80과 22 두 포트로 제한했다. DB 포트와 전체 포트 범위 `0–65535`는 공개하지 않았다. |

SSH나 DB 포트를 `0.0.0.0/0`에 열면 인터넷의 모든 IPv4 주소에서 해당 포트에 접속을 시도할 수 있어 자동 스캔과 인증 공격에 노출된다. 이번 실습에서는 SSH를 관리 PC의 공인 IP `/32`로 제한했다. 관리 PC의 주소가 바뀌면 SSH 규칙을 새 주소의 `/32`로 갱신한다. 향후 DB가 필요하면 프라이빗 서브넷에 배치하고, DB 보안 그룹에서 해당 포트를 애플리케이션 보안 그룹에만 허용한다.

### 실습 IAM 정책과 권한 오류 대응

보안 그룹은 EC2의 네트워크 트래픽을 제어하며, IAM은 사용자나 역할이 호출할 수 있는 AWS API를 제어한다. 배포와 정리는 비루트 IAM 사용자 `b3-1-lab`으로 진행했다. 인라인 정책 `B3-1-SeoulLab`은 서울 리전에서 EC2 조회와 실습용 리소스 생성·연결·수정·삭제에 필요한 작업을 허용했다. 예를 들어 `ec2:CreateVpc`, `ec2:CreateRoute`, `ec2:RunInstances`, `ec2:TerminateInstances`를 사용했다. `AdministratorAccess`, S3, RDS 및 IAM 관리 권한은 부여하지 않았다.

정책은 리전과 API 작업으로 범위를 제한했다. 리소스 ID나 `Project=b3-1` 태그 조건은 정책에 적용하지 않았다. 태그는 실습 리소스를 찾고 정리하는 데 사용했다.

권한 오류가 발생하면 아래 순서로 필요한 권한만 추가한다.

1. `AccessDenied` 메시지에서 거부된 API 작업, 관련 리소스, 리전을 확인한다.
2. 해당 API가 과제 수행에 필요한지 판단한다. 이번 실습에서는 EC2 시작 화면이 `ec2:GetSecurityGroupsForVpc` 권한 없이 선택한 보안 그룹을 검증할 수 없다고 표시했다.
3. 기존 `B3-1-SeoulLab` 정책에 해당 조회 작업만 추가하고 서울 리전 조건을 유지한다.
4. 같은 화면에서 보안 그룹을 다시 선택해 확인하고 EC2 시작을 재시도한다. 이번 실습에서는 정책 수정 후 인스턴스 시작을 완료했다.
5. 실습에 필요 없는 권한은 추가하지 않는다. 예를 들어 콘솔의 자동 복구 이벤트를 보는 AWS Health 조회 권한은 SSH와 HTTP 검증에 필요하지 않아 추가하지 않았다. 임시 권한을 부여한 경우 사용이 끝나면 제거한다.

## 서버 내부 검증

SSH로 `ec2-user`에 접속한 직후 초기 설정과 Nginx 실행 상태를 확인했다. 이어서 서버 내부 HTTP 응답과 인터넷 아웃바운드를 검증했다.

| 확인 항목 | 실제 결과 |
| --- | --- |
| 공인 IPv4로 SSH 접속 | `ec2-user` 로그인 성공 |
| `sudo cloud-init status --wait` | `status: done` |
| `systemctl is-active nginx` | `active` |
| `GET http://localhost/` | HTTP 200 |
| `GET http://localhost/health` | `HTTP/1.1 200 OK`, 본문 `OK` |
| EC2에서 `https://example.com/` 요청 | HTTP 200. 인터넷 아웃바운드 통신 확인 |

## 외부 접속 검증

- **선택 방식 B · GET `/health`**
- **검증 당시 URL** `http://3.35.238.138/health`
- **실행 위치** SSH 세션 밖의 실습 PC에서 Windows PowerShell 사용
- **실제 결과** `HTTP/1.1 200 OK`, 응답 본문 `OK`
- **증빙** [외부 접속 결과 스크린샷](docs/health.png)

방식 B를 선택한 이유는 한 번의 요청으로 실제 URL, HTTP 상태 코드, 고정 응답 본문을 함께 확인하고 같은 화면에 증빙을 남길 수 있기 때문이다.

```powershell
curl.exe --noproxy "*" -i --connect-timeout 5 http://3.35.238.138/health
```

## 트러블슈팅

첫 SSH 시도에서는 개인키의 저장 경로가 명령에 지정한 경로와 달라 `No such file or directory`가 발생했다. 파일을 다운로드 폴더로 옮긴 뒤에는 Windows 파일 권한 때문에 `UNPROTECTED PRIVATE KEY FILE` 및 `bad permissions`가 발생했다. 오류에 표시된 그룹 권한과 상속 권한을 개인키 파일에서 제거한 뒤, 같은 키로 다시 접속해 성공을 확인했다. 상세 기록은 [트러블슈팅 보고서](docs/troubleshooting.md)에 있다.

### 외부 HTTP 접속이 실패했을 때 점검 순서

1. **라우팅** — EC2가 속한 서브넷과 라우팅 테이블의 연결, `0.0.0.0/0 → Internet Gateway` 경로의 활성 상태, Internet Gateway의 VPC 연결을 확인한다.
2. **보안 그룹** — EC2에 실제로 연결된 그룹에서 TCP 80을 `0.0.0.0/0`에 허용하는지 확인한다. SSH도 실패하면 TCP 22의 소스가 현재 관리 PC의 공인 IPv4 `/32`와 일치하는지 확인한다.
3. **퍼블릭 IP 또는 DNS** — EC2의 현재 퍼블릭 IPv4와 요청 주소를 대조한다. 도메인을 쓴다면 DNS가 현재 서비스 주소를 가리키는지 확인한다.
4. **서버 프로세스와 로그** — SSH에서 `systemctl is-active nginx`와 `curl -i http://localhost/health`를 실행한다. 초기 설치 오류는 `/var/log/cloud-init-output.log`, Nginx 실행 오류는 `journalctl -u nginx`와 `/var/log/nginx/error.log`, 요청 도달 여부는 `/var/log/nginx/access.log`에서 확인한다. 내부 요청이 200인데 외부 요청이 접근 로그에 없다면 라우팅, IP, 보안 그룹을 다시 대조한다.

## 확장과 비용 대응

현재 구조에서는 EC2 한 대가 모든 요청을 처리한다. 인스턴스 장애가 곧 서비스 중단으로 이어지고, 트래픽이 늘면 CPU·메모리·네트워크 처리량이 병목이 될 수 있다. 확장 시에는 두 가용 영역에 EC2를 배치하고 Application Load Balancer(ALB)로 요청을 분산할 수 있다. ALB는 `/health`로 정상 대상을 확인하고, EC2 보안 그룹의 HTTP 인바운드는 ALB 보안 그룹에서 오는 요청으로 제한한다.

확장 후에는 요청 수, 응답 지연, HTTP 5xx 비율, 정상 대상 수와 EC2 CPU 사용률을 확인한다. 예상치 못한 비용이 있다면 Billing에서 청구 기간과 서비스·리전을 먼저 좁힌다. 이후 실행 중인 EC2, 미사용 EBS 및 스냅샷, 퍼블릭 IPv4·Elastic IP, NAT Gateway, ALB, RDS를 살펴보고 `Project=b3-1` 태그와 리소스 ID를 대조한다. 실습용으로 확인된 리소스를 정리한 뒤 사용량 반영 시점을 고려해 다시 확인한다. 이번 실습에서는 ALB 확장과 Billing 조회를 실시하지 않았다.

## 리소스 정리 결과

외부 접속 증빙을 저장한 뒤 EC2를 종료했다. 콘솔에서 인스턴스가 `Terminated` 상태인 것, 루트 EBS 볼륨이 조회되지 않는 것, 실습용 Elastic IP 할당이 없는 것을 확인했다. 실습용 Internet Gateway는 VPC에서 분리한 뒤 삭제했고, 서브넷, 라우팅 테이블, 보안 그룹, VPC 및 키 페어도 정리했다. 삭제 대상은 `b3-1-` 이름 접두사, `Project=b3-1` 태그, 실제 리소스 ID를 대조해 식별했다.

위 외부 URL은 배포 당시 검증에 사용한 주소다. 인스턴스 종료 전의 응답은 제출한 스크린샷에서 확인할 수 있다.

## 제출 산출물

- [아키텍처 다이어그램 · PNG](docs/architecture.png)
- [외부 접속 증빙 · GET /health, HTTP 200 OK](docs/health.png)
- [트러블슈팅 보고서 · SSH 개인키 권한 오류](docs/troubleshooting.md)
- [리소스 정리 체크리스트](docs/cleanup-checklist.md)