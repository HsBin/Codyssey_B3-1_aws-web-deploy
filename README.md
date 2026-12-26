# B3-1 · 내가 만든 웹사이트를 인터넷에 올려 누구나 쓰게 하기

AWS 서울 리전(`ap-northeast-2`)에 VPC와 퍼블릭 서브넷을 구성하고, EC2 한 대에 Nginx 웹 서비스를 배포했다. 서버 내부 동작과 외부 접속을 검증한 뒤 실습 리소스를 정리했다.

## 아키텍처 및 배포 구성

![서울 리전 EC2 웹 서비스 아키텍처](docs/architecture.png)

| 항목 | 실제 구성 |
| --- | --- |
| VPC | IPv4 CIDR `10.0.0.0/16` |
| 퍼블릭 서브넷 | IPv4 CIDR `10.0.1.0/24`, 가용 영역 `ap-northeast-2a` |
| 인터넷 게이트웨이 | VPC에 연결한 Internet Gateway 1개 |
| 라우팅 테이블 | `b3-1-public-rt`를 실습 서브넷에 명시적으로 연결하고 `0.0.0.0/0 → Internet Gateway` 경로 추가 |
| EC2 | `b3-1-web` (`i-066bc5242f12b2ce8`), 프리 티어 사용 가능으로 표시된 `t3.micro` 1대, Amazon Linux 2023 x86_64, CPU 크레딧 모드 Standard |
| 퍼블릭 IPv4 | 자동 할당 IPv4 사용. Elastic IP 할당 없음 |
| 스토리지 | 8 GiB gp3 루트 EBS 볼륨, 인스턴스 종료 시 삭제 |
| 보안 그룹 | `b3-1-web-sg`. HTTP TCP 80은 `0.0.0.0/0`, SSH TCP 22는 실습 PC의 공인 IPv4 `/32`에서 허용 |
| 웹 서버 | EC2 사용자 데이터로 [bootstrap.sh](bootstrap.sh)를 실행해 Nginx를 설치하고 `/`와 `/health`를 구성 |

외부 PC의 HTTP 요청은 EC2의 퍼블릭 IPv4로 전송된다. Internet Gateway를 통해 VPC로 들어온 요청은 EC2에 연결된 보안 그룹에서 TCP 80 접근이 허용되면 Nginx에 도달한다. 퍼블릭 서브넷의 기본 경로는 응답과 인터넷 아웃바운드 통신에 사용된다.

## IAM과 접근 제어

배포와 정리는 비루트 IAM 사용자 `b3-1-lab`으로 수행했다. 인라인 정책 `B3-1-SeoulLab`은 서울 리전의 EC2 조회와 실습에 필요한 VPC, 서브넷, 인터넷 게이트웨이, 라우팅 테이블, 보안 그룹, 키 페어, 인스턴스 및 볼륨 작업을 허용했다. `AdministratorAccess`와 S3·RDS 권한은 부여하지 않았다.

정책의 범위는 리전과 API 작업 단위로 제한했다. 리소스 ID나 `Project=b3-1` 태그 조건은 정책에 적용하지 않았다. 보안 그룹은 EC2의 네트워크 접근을 제어하고, IAM 정책은 실습 사용자의 AWS API 호출을 제어한다.

## 서버 내부 검증

| 검증 항목 | 실제 결과 |
| --- | --- |
| SSH 접속 | `ec2-user`로 접속 성공 |
| `sudo cloud-init status --wait` | `status: done` |
| `systemctl is-active nginx` | `active` |
| `GET http://localhost/` | HTTP 200 |
| `GET http://localhost/health` | `HTTP/1.1 200 OK`, 본문 `OK` |
| EC2에서 `https://example.com/` 요청 | HTTP 200. 인터넷 아웃바운드 통신 확인 |

## 외부 접속 검증

- **선택 방식 B · GET `/health`**
- **검증 당시 URL** `http://3.35.238.138/health`
- **실행 위치** SSH 세션 밖의 실습 PC에서 Windows PowerShell 사용
- **실제 결과** `HTTP/1.1 200 OK`, 본문 `OK`
- **제출 증빙** [외부 접속 결과 스크린샷](docs/external-health.png)

```powershell
curl.exe --noproxy "*" -i --connect-timeout 5 http://3.35.238.138/health
```

## 트러블슈팅

Windows에서 SSH 개인키 파일의 접근 권한이 너무 넓어 OpenSSH가 키 사용을 거부했다. 오류 메시지로 원인을 확인하고, 개인키 파일의 상속 권한과 오류에 표시된 그룹의 접근 권한을 제거했다. 같은 키로 다시 접속해 성공을 확인했다.

## 리소스 정리

외부 접속 증빙을 저장한 뒤 EC2 인스턴스를 종료하고 콘솔에서 `Terminated` 상태를 확인했다. 루트 EBS 볼륨이 목록에서 조회되지 않는 것과 실습용 Elastic IP 할당이 없음을 확인했다. 서브넷, 사용자 지정 라우팅 테이블, 보안 그룹, 인터넷 게이트웨이, VPC 및 실습용 키 페어도 정리했다. 선택 항목인 Billing 조회는 실시하지 않았다.

위 URL은 배포 당시 검증에 사용한 주소다. 인스턴스 종료 전의 정상 응답은 제출한 스크린샷에서 확인할 수 있다.

## 제출 산출물

- [아키텍처 다이어그램 · PNG](docs/architecture.png)
- [외부 접속 증빙 · GET /health, HTTP 200 OK](docs/external-health.png)
- [트러블슈팅 보고서 · SSH 개인키 권한 오류](docs/troubleshooting.md)
- [리소스 정리 체크리스트](docs/cleanup-checklist.md)