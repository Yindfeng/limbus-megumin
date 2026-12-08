from pathlib import Path
import json,sys,copy
import install
ROOT=Path(__file__).resolve().parent
STATE=ROOT/'Backup-Text'

def prepare(locale):
    patches=install.read(ROOT/'Assets/Locale/megumin-text.json')['patches']
    changes=[]
    for filename in dict.fromkeys(p['file'] for p in patches):
        target=install.safe(locale,filename)
        before=target.read_bytes();original=json.loads(before.decode('utf-8-sig'));result=copy.deepcopy(original)
        for p in (p for p in patches if p['file']==filename):
            matches=[r for r in result['dataList'] if r.get('id')==p['id']]
            if len(matches)!=1:raise RuntimeError('汉化版本不兼容，无法找到唯一目标：'+str(p['id']))
            parent=matches[0]
            for key in p['path'][:-1]:parent=parent[key]
            key=p['path'][-1]
            if not isinstance(parent[key],str):raise RuntimeError('汉化字段格式不兼容')
            # Skill tier indices must continue to mean the same levels.
            if p['path'][0]=='levelList' and parent.get('level') != [1,3,4][p['path'][1]]:
                raise RuntimeError('技能等级结构已变化，已停止')
            parent[key]=p['after']
        if result!=original:
            changes.append((target,before,(json.dumps(result,ensure_ascii=False,indent=2)+'\n').encode('utf-8')))
    return changes

def main():
    install.guard()
    if len(sys.argv)>1 and sys.argv[1]=='restore':
        if not (STATE/'Backup/state.json').exists():raise RuntimeError('未找到本包的文字备份')
        install.restore(STATE);print('惠惠文字已还原。');return
    print('惠惠 E.G.O 中文文字补丁（普通觉醒）')
    print('修改名称与字幕；保留技能数值、效果说明及其他角色文字。')
    print('请输入现有 LLC_zh-CN 汉化文件夹；也可输入边狱公司的游戏文件夹。')
    locale=Path(input('文件夹路径：').strip().strip('"'))
    if (locale/'LimbusCompany_Data').is_dir():locale=locale/'LimbusCompany_Data/Lang/LLC_zh-CN'
    changes=prepare(locale)
    if not changes:print('当前文字已经是惠惠版本。');return
    print('将更新',len(changes),'个文件中的惠惠条目；原文件保存在本包 Backup-Text 中。')
    if input('安装文字补丁？输入 Y 确认：').strip().lower() not in ('y','yes','是'):return
    install.guard();STATE.mkdir(exist_ok=True);install.commit(STATE,changes)
    print('文字补丁安装完成，请重新启动游戏。卸载请使用 TextUninstaller.bat。')

if __name__=='__main__':
    try:main()
    except Exception as e:print('文字补丁未完成：',str(e));sys.exit(1)
