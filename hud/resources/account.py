#!/usr/bin/python3 -I
"""Account & quota guard for AI Channel HUD. Supports empty/custom protected.json and dynamic Node/CLI lookup."""
import fcntl, hashlib, json, os, re, secrets, shutil, subprocess, sys, tempfile
from pathlib import Path

H = Path.home().resolve()
L = Path(__file__).resolve().parent
CFG = H / '.config/ai-channel-monitor'
SELECTION = CFG / 'selection.json'
PROTECTED_CFG = CFG / 'protected.json'
PROFILES = H / '.gemini-accounts'
AUTH = H / '.gemini-app2api-mcp/auth.json'
CLI = H / '.gemini-app2api-cli/auth.json'


def resolve_node():
    candidates = [
        L.parent / 'Helpers/node',
        H / '.local/bin/node',
        H / '.local/opt/node/bin/node',
        Path('/opt/homebrew/bin/node'),
        Path('/usr/local/bin/node'),
    ]
    which_node = shutil.which('node')
    if which_node:
        candidates.append(Path(which_node))
    for p in candidates:
        if p.is_file() and os.access(p, os.X_OK):
            return p
    raise ValueError('未找到 node 运行时，请安装 Node.js >= 22。')


def resolve_cli_js():
    candidates = [
        L / 'cli/extensions/cli/cli.js',
        H / '.local/opt/node/lib/node_modules/gemini-app-cli/extensions/cli/cli.js',
        H / '.local/opt/node/lib/node_modules/mcp-gemini-app/extensions/cli/cli.js',
        Path('/opt/homebrew/lib/node_modules/gemini-app-cli/extensions/cli/cli.js'),
        Path('/opt/homebrew/lib/node_modules/mcp-gemini-app/extensions/cli/cli.js'),
        Path('/usr/local/lib/node_modules/gemini-app-cli/extensions/cli/cli.js'),
        Path('/usr/local/lib/node_modules/mcp-gemini-app/extensions/cli/cli.js'),
    ]
    for bin_name in ('gemini-app', 'mcp-gemini-app'):
        b = H / '.local/bin' / bin_name
        if b.exists():
            r = b.resolve()
            candidates.append(r.parent / 'cli.js')
            candidates.append(r.parent.parent / 'extensions/cli/cli.js')
    for p in candidates:
        if p.is_file():
            return p
    raise ValueError('未找到 gemini-app-cli / mcp-gemini-app，请先运行安装脚本。')


def resolve_switch_js():
    for p in (L / 'gemini-switch.js', H / '.local/bin/gemini-switch'):
        if p.is_file():
            return p
    raise ValueError('未找到 gemini-switch 脚本。')


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def data(p):
    check(p.resolve() == p and p.is_file(), f'文件缺失或路径异常：{p.name}')
    return json.loads(p.read_text())


def save(p, d):
    check(p.resolve() == p and H in p.parents, '拒绝写入链接或外部路径')
    p.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    tmp = p.with_name('.save-' + secrets.token_hex(8))
    try:
        with tmp.open('x') as fp:
            json.dump(d, fp, ensure_ascii=False, indent=2)
        tmp.chmod(0o600)
        tmp.replace(p)
    finally:
        tmp.unlink(missing_ok=True)


def normalize_email(raw):
    addr = str(raw).lower().strip()
    check(re.fullmatch(r'[a-z0-9_+.-]+@[a-z0-9.-]+\.[a-z]{2,}', addr), '请填写专用小号的完整邮箱。')
    user, domain = addr.split('@')
    normal = user.split('+')[0].replace('.', '') + '@gmail.com' if domain in ('gmail.com', 'googlemail.com') else addr
    return addr, normal


def load_policies():
    out = []
    for p in (PROTECTED_CFG, L / 'protected.json'):
        if p.is_file() and not p.is_symlink():
            try:
                obj = json.loads(p.read_text())
                if isinstance(obj.get('entries'), list) and obj['entries']:
                    out.append(obj)
            except Exception:
                pass
    return out


def email(raw):
    addr, normal = normalize_email(raw)
    for policy in load_policies():
        salt = str(policy.get('salt', ''))
        check(hashlib.sha256((salt + normal).encode()).hexdigest() not in policy['entries'], '主号禁止用于这个通道。')
    return addr


def entry(p):
    obj = data(p)
    check(obj.get('refresh'), '授权不完整，请重新登录或核对小号。')
    return email(obj.get('accountEmail'))


def state(create_if_missing=False):
    if not SELECTION.exists() and create_if_missing:
        save(SELECTION, {'selected': '', 'approved': {}})
    s = data(SELECTION)
    check(isinstance(s.get('approved'), dict), '小号列表异常')
    return s


def profile(s, name):
    check(re.fullmatch(r'[A-Za-z0-9_-][A-Za-z0-9_.-]*', name) and name in s['approved'], '只允许已明确批准的小号。请先在 HUD 或 CLI 添加/确认。')
    addr = entry(PROFILES / name / 'mcp-auth.json')
    check(addr == s['approved'][name], '保存的账号与已批准小号不符。')
    return addr


def active(s):
    check(s.get('selected'), '未登录或未选中账号，请先在 AI 通道登录。')
    who = profile(s, s.get('selected', ''))
    check(entry(AUTH) == who, '当前登录与菜单选择不符，已停止。请重新在 AI 通道切换确认。')
    return who


def clean(node_bin):
    return {
        'HOME': str(H),
        'PATH': f"{node_bin.parent}:{H / '.local/bin'}:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
        'LANG': 'en_US.UTF-8',
    }


def use(s, name):
    node = resolve_node()
    switch_js = resolve_switch_js()
    target = profile(s, name)
    check(sum(p.name.casefold() == name.casefold() for p in PROFILES.iterdir() if p.is_dir()) == 1, '资料名重复，已停止。')
    root = PROFILES / name
    check(PROFILES.resolve() == PROFILES and root.resolve() == root, '资料路径异常')
    for x in (AUTH, CLI):
        check(not x.is_symlink(), f'拒绝符号链接凭据路径：{x}')
    with tempfile.TemporaryDirectory() as d:
        subprocess.run(
            [str(node), str(switch_js), 'use', name],
            check=True,
            env=dict(clean(node), PI_CODING_AGENT_DIR=d),
            stdout=subprocess.DEVNULL,
        )
    check(entry(AUTH) == entry(CLI) == target, '切换结果不一致，暂停请求。')
    s['selected'] = name
    save(SELECTION, s)
    print('已选中', target)


def protect_email(raw):
    _, normal = normalize_email(raw)
    if PROTECTED_CFG.is_file() and not PROTECTED_CFG.is_symlink():
        policy = json.loads(PROTECTED_CFG.read_text())
    else:
        policy = {'salt': secrets.token_hex(16), 'entries': []}
    salt = str(policy.get('salt') or secrets.token_hex(16))
    digest = hashlib.sha256((salt + normal).encode()).hexdigest()
    entries = list(policy.get('entries') or [])
    if digest not in entries:
        entries.append(digest)
    save(PROTECTED_CFG, {'salt': salt, 'entries': entries})
    print('已加入受保护主号列表（仅保存加盐哈希）：', normal)


def authorize(s):
    node = resolve_node()
    wanted = email(input('输入用于 AI 通道的小号邮箱（不要输入密码）：'))
    if s.get('selected'):
        try:
            current = active(s)
            if current == wanted:
                print('已授权并选中该小号。')
                return
        except ValueError:
            pass
    check(input('确认 ' + wanted + ' 是专用小号，并允许在菜单中查看额度？输入 YES：') == 'YES', '已取消')
    PROFILES.mkdir(parents=True, exist_ok=True, mode=0o700)
    existing = [p for p in PROFILES.glob('*/mcp-auth.json') if p.is_file() and data(p).get('accountEmail', '').lower() == wanted]
    check(len(existing) <= 1, '存在重复资料，请先核对。')
    if existing:
        dest = existing[0]
        check(entry(dest) == wanted, '账号不匹配')
    else:
        dest = PROFILES / ('local-' + secrets.token_hex(4)) / 'mcp-auth.json'
        if AUTH.exists() and entry(AUTH) == wanted:
            save(dest, data(AUTH))
        else:
            with tempfile.TemporaryDirectory() as tmp:
                staging = Path(tmp).resolve() / 'auth.json'
                subprocess.run([str(node), str(L / 'login.mjs'), '--accept-terms'], env=dict(clean(node), GEMINI_MCP_AUTH_PATH=str(staging)), check=True)
                check(entry(staging) == wanted, '网页返回了其他账号，没有启用。')
                save(dest, data(staging))
    name = dest.parent.name
    check(name not in s['approved'] or s['approved'][name] == wanted, '资料名冲突')
    s['approved'][name] = wanted
    use(s, name)


def main(name, args):
    CFG.mkdir(parents=True, exist_ok=True, mode=0o700)
    if name == 'ai-channel-account' and len(args) == 2 and args[0] == 'protect':
        return protect_email(args[1])
    write = (name == 'gemini-switch' and args[:1] in (['use'], ['approve'])) or (name == 'ai-channel-account' and args == ['authorize'])
    with (CFG / 'switch.lock').open('a') as fp:
        fcntl.flock(fp, (fcntl.LOCK_EX if write else fcntl.LOCK_SH) | fcntl.LOCK_NB)
        s = state(create_if_missing=write)
        if name == 'ai-channel-account' and args == ['authorize']:
            return authorize(s)
        if name == 'gemini-switch' and len(args) == 3 and args[0] == 'approve':
            key, address = args[1], email(args[2])
            check(key not in s['approved'] or s['approved'][key] == address, '资料已变更，请先核对。')
            s['approved'][key] = address
            return use(s, key)
        if name == 'gemini-switch' and len(args) == 2 and args[0] == 'use':
            return use(s, args[1])
        if name in ('ai-channel-account', 'gemini-switch') and args in ([], ['status']):
            print(active(s))
            return
        check(name == 'gemini-app' and args == ['quota', '--json'], '此入口只服务于菜单栏查额。')
        active(s)
        path = Path(os.environ.get('GEMINI_CLI_AUTH_PATH') or CLI)
        if path in (CLI, AUTH):
            check(entry(path) == active(s), '命令行账号不一致。')
        else:
            check(args == ['quota', '--json'] and path.parent.parent == PROFILES and path.name == 'mcp-auth.json', '不允许外部授权路径。')
            profile(s, path.parent.name)
        node = resolve_node()
        cli_js = resolve_cli_js()
        sys.exit(subprocess.run([str(node), str(cli_js), *args], env=dict(clean(node), GEMINI_CLI_AUTH_PATH=str(path))).returncode)


if __name__ == '__main__':
    os.umask(0o077)
    try:
        main(sys.argv[1], sys.argv[2:])
    except BlockingIOError:
        print('已有操作进行中，请稍后再试。', file=sys.stderr)
        sys.exit(2)
    except Exception as e:
        print(str(e) if type(e) is ValueError else f'操作未完成：{e}', file=sys.stderr)
        sys.exit(2)
