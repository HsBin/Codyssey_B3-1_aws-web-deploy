# 트러블슈팅 보고서 · Windows SSH 개인키 권한 오류

- 실습 환경: Windows PowerShell → AWS 서울 리전 EC2
- 접속 대상: `b3-1-web` (`i-066bc5242f12b2ce8`)
- 운영체제 및 로그인 사용자: Amazon Linux 2023, `ec2-user`

## 1. 증상

PowerShell에서 SSH로 접속할 때 처음에는 `Identity file ... not accessible: No such file or directory`가 표시됐다. 명령에 지정한 다운로드 폴더에 키가 없었고, 실제로는 OneDrive 바탕 화면에 저장돼 있었다.

`b3-1-key.pem`을 다운로드 폴더로 옮긴 뒤 재시도하자 파일 경로 오류는 사라졌지만, 아래 메시지와 함께 접속이 실패했다.

```text
WARNING: UNPROTECTED PRIVATE KEY FILE!
This private key will be ignored.
Load key "...b3-1-key.pem": bad permissions
Permission denied (publickey,gssapi-keyex,gssapi-with-mic).
```

## 2. 원인 가설

키를 옮긴 뒤 발생한 오류는 Windows의 파일 접근 권한이 너무 넓어서 OpenSSH가 개인키를 무시한 것으로 추정했다.

## 3. 검증

오류 메시지에 `CodexSandboxUsers` 그룹의 접근 권한을 제거하라는 안내가 표시됐다. 또한 SSH가 `bad permissions`를 이유로 해당 키를 무시했다고 명시했다. 앞선 접속 시도에서 서버의 호스트 키 확인 메시지가 표시됐으므로, SSH 서버까지 연결은 도달한 상태였다.

## 4. 조치

`b3-1-key.pem` 파일에 현재 Windows 사용자의 읽기 권한을 명시적으로 부여했다. 이어 상위 폴더에서 상속된 권한을 제거하고, 오류에 표시된 그룹의 권한을 해당 파일에서 제거했다.

```powershell
$key = "$env:USERPROFILE\Downloads\b3-1-key.pem"
icacls.exe $key /grant:r "$($env:USERNAME):(R)"
icacls.exe $key /inheritance:r
icacls.exe $key /remove "*S-1-5-21-3088213091-3289841879-1548937673-1003"
ssh -o ConnectTimeout=10 -i "$key" ec2-user@3.35.238.138
```

## 5. 결과

Windows에서 개인키 파일 권한을 수정한 뒤, 동일한 키와 퍼블릭 IPv4로 SSH 접속을 재시도했다. Amazon Linux 2023 배너가 표시되고 프롬프트가 `[ec2-user@ip-10-0-1-187 ~]$`로 바뀌어 EC2에 로그인했음을 확인했다.

### SSH 재접속 성공

```text
PS C:\WINDOWS\System32> ssh -o ConnectTimeout=10 -i "$key" ec2-user@3.35.238.138
```

배너에 `Amazon Linux 2023`이 표시됐으며, 로그인 후 프롬프트는 다음과 같았다.

```text
[ec2-user@ip-10-0-1-187 ~]$
```

### SSH 세션에서 Nginx와 네트워크 확인

아래는 접속한 EC2에서 실행한 명령과 응답이다. `/health`의 HTTP 헤더는 상태 코드와 서버 정보만 발췌했다.

```text
[ec2-user@ip-10-0-1-187 ~]$ sudo cloud-init status --wait
status: done

[ec2-user@ip-10-0-1-187 ~]$ systemctl is-active nginx
active

[ec2-user@ip-10-0-1-187 ~]$ curl -i http://localhost/health
HTTP/1.1 200 OK
Server: nginx/1.30.8

OK

[ec2-user@ip-10-0-1-187 ~]$ curl -sS -o /dev/null -w '%{http_code}\n' http://localhost/
200

[ec2-user@ip-10-0-1-187 ~]$ curl -sS -o /dev/null -w '%{http_code}\n' https://example.com/
200
```

파일 권한 수정 후 SSH 접속에 성공했고, 같은 세션에서 Nginx가 실행 중이며 로컬 HTTP 요청과 인터넷 아웃바운드 요청에 모두 정상 응답이 돌아오는 것을 확인했다. 외부 PC에서 별도로 검증한 퍼블릭 `/health` 응답은 [외부 접속 스크린샷](health.png)에 남겼다.

## 6. 재발 방지

- SSH 접속 전에 `Test-Path -LiteralPath $key`로 개인키 경로를 확인한다.
- 개인키를 다른 폴더로 옮긴 뒤에는 `icacls.exe $key`로 상속 권한과 다른 사용자·그룹에 부여된 권한을 확인한다.
- 개인키는 본인만 접근할 수 있는 위치에 보관하고 제출 폴더나 저장소에 넣지 않는다.
