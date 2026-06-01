"""
北京数据充实脚本 — 更新景点详细描述/评分 + 修复餐厅表 + 导入北京餐厅
用于阶段性功能展示
"""
import asyncio
import io
import sys
import os

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "src"))
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')


BEIJING_SITE_DETAILS = {
    "故宫博物院": {
        "description": "世界五大宫之首，明清两代二十四位皇帝的皇家宫殿。占地72万平方米，拥有宫殿8707间，是中国古代宫廷建筑之精华。必看：太和殿、乾清宫、御花园、珍宝馆、钟表馆。建议游览4-6小时。",
        "rating": 4.9,
    },
    "八达岭长城": {
        "description": "明长城中保存最完好、最具代表性的一段，海拔1015米。'不到长城非好汉'的出处。长城如巨龙蜿蜒于崇山峻岭之间，气势磅礴。建议乘坐缆车上山节省体力，游览2-3小时。",
        "rating": 4.8,
    },
    "天坛公园": {
        "description": "明清两代皇帝祭天祈谷的场所，占地273万平方米。祈年殿是北京标志性建筑之一，蓝色琉璃瓦象征天空。回音壁、三音石等声学奇迹令人称奇。建议游览2-3小时。",
        "rating": 4.8,
    },
    "颐和园": {
        "description": "中国现存规模最大、保存最完整的皇家园林，世界文化遗产。以昆明湖和万寿山为主体，长廊728米绘有彩画14000余幅。佛香阁、十七孔桥、石舫是不可错过的经典。建议游览3-4小时。",
        "rating": 4.8,
    },
    "圆明园": {
        "description": "清代大型皇家园林，被誉为'万园之园'。虽经战火毁坏，但西洋楼遗址区的大水法残垣依然震撼人心。荷花季（7-8月）景色最美。含长春园、绮春园、圆明园三园。建议游览3小时。",
        "rating": 4.6,
    },
    "北海公园": {
        "description": "中国现存最古老、最完整的皇家园林之一，距今已有千年历史。白塔耸立于琼华岛之巅，'让我们荡起双桨'的经典画面就出自这里。可划船游湖，赏九龙壁。建议游览2小时。",
        "rating": 4.6,
    },
    "景山公园": {
        "description": "位于北京中轴线上，曾是元明清三代的皇家御苑。万春亭是俯瞰故宫全景的最佳机位，日落时分紫禁城金光灿烂。崇祯皇帝自缢处在此。建议游览1-2小时。",
        "rating": 4.5,
    },
    "雍和宫": {
        "description": "北京最大的藏传佛教寺院，原为雍正皇帝府邸。万福阁内26米高的白檀木弥勒大佛令人叹为观止。香火极旺，尤其是春节期间。建议游览1-2小时。",
        "rating": 4.6,
    },
    "恭王府": {
        "description": "清代规模最大的王府，曾是和珅的宅邸。'一座恭王府，半部清代史'。后花园的福字碑是康熙御笔，号称'天下第一福'。建议游览2-3小时。",
        "rating": 4.6,
    },
    "什刹海": {
        "description": "北京内城最古老的水域，包括前海、后海、西海。银锭桥上看西山是'燕京八景'之一。酒吧街、胡同游、冬季溜冰，四季各有风味。建议游览1-2小时。",
        "rating": 4.5,
    },
    "南锣鼓巷": {
        "description": "北京最古老的街区之一，拥有740年历史。鱼骨形的胡同格局保存完好，两侧分布着明清时期的四合院。特色小店、文创空间、传统小吃云集。建议游览1-2小时。",
        "rating": 4.5,
    },
    "798艺术区": {
        "description": "由老国营电子厂改造而成的艺术区，是北京最具活力的当代艺术地标。画廊、设计工作室、咖啡馆、涂鸦墙遍布园区。免费的UCCA尤伦斯当代艺术中心必逛。建议游览2-3小时。",
        "rating": 4.5,
    },
    "鸟巢（国家体育场）": {
        "description": "2008年北京奥运会主体育场，钢结构编织外观如鸟巢而得名。现为大型演出和体育赛事场馆，可购票入内参观。夜晚灯光效果极佳。建议游览1小时。",
        "rating": 4.4,
    },
    "水立方（国家游泳中心）": {
        "description": "2008年奥运会游泳比赛场馆，ETFE膜结构蓝色气泡外观极具未来感。现已改造为'冰立方'，可体验冰壶、滑冰。建议游览1小时。",
        "rating": 4.3,
    },
    "天安门广场": {
        "description": "世界上最大的城市中心广场，面积44万平方米。人民英雄纪念碑、毛主席纪念堂、人民大会堂、国家博物馆环抱四周。升旗仪式每天清晨举行，庄严肃穆。建议游览1-2小时。",
        "rating": 4.7,
    },
    "国家博物馆": {
        "description": "世界上单体建筑面积最大的博物馆，馆藏文物140余万件。古代中国基本陈列是精华，后母戊鼎、四羊方尊等国宝级文物在此展出。免费但需提前预约。建议游览3-4小时。",
        "rating": 4.8,
    },
    "前门大街": {
        "description": "北京最古老的商业街之一，明清时期就是繁华的商贸中心。大栅栏内老字号林立：全聚德、同仁堂、瑞蚨祥、内联升。铛铛车（有轨电车）是特色体验。建议游览1-2小时。",
        "rating": 4.4,
    },
    "王府井": {
        "description": "北京最著名的商业街，有'金街'之称。王府井小吃街汇聚各地美食，百货大楼和apm商场是购物天堂。王府井天主教堂（东堂）是浪漫打卡地。建议游览1-2小时。",
        "rating": 4.3,
    },
    "三里屯": {
        "description": "北京最时尚的潮流地标，太古里南区/北区聚集国际大牌和网红餐厅。酒吧街是夜生活圣地，使馆区银杏大道秋天绝美。建议游览1-2小时。",
        "rating": 4.3,
    },
    "清华大学": {
        "description": "中国最顶尖的高等学府，校园前身为皇家园林清华园。二校门、荷塘月色、水木清华是经典景点。需提前预约参观。建议游览2-3小时。",
        "rating": 4.6,
    },
    "北京大学": {
        "description": "中国最著名的高等学府，未名湖、博雅塔、燕园是标志性景观。校园内古建筑与现代教学楼交相辉映。需提前预约。建议游览2小时。",
        "rating": 4.6,
    },
    "中国国家图书馆": {
        "description": "亚洲最大、世界第三的国家图书馆。总馆新馆外观如巨型书册，中庭空间震撼。需办读者卡入内。建议游览1小时。",
        "rating": 4.4,
    },
    "明十三陵": {
        "description": "明朝十三位皇帝的陵墓群，世界文化遗产。定陵是唯一发掘的地下宫殿，长陵祾恩殿气势宏伟。神道石像生群雕刻精美。位于昌平区，建议游览3-4小时。",
        "rating": 4.5,
    },
    "香山公园": {
        "description": "北京西郊的皇家山林公园，秋季红叶是京城一绝。香炉峰（鬼见愁）海拔575米可远眺京城。碧云寺、双清别墅散布山间。建议游览3-4小时。",
        "rating": 4.5,
    },
    "周口店遗址": {
        "description": "'北京人'头盖骨的发现地，世界文化遗产。博物馆展示了人类进化历程和考古发掘成果。猿人洞、山顶洞遗址可参观。位于房山区。建议游览2小时。",
        "rating": 4.3,
    },
    "大观园": {
        "description": "根据《红楼梦》描写建造的古典园林，1984年为拍摄电视剧而建。潇湘馆、怡红院、蘅芜苑等院落忠实还原书中场景。红学爱好者必游。建议游览2小时。",
        "rating": 4.2,
    },
    "古北水镇": {
        "description": "司马台长城脚下的北方水镇，仿江南水乡风格打造。夜景尤其迷人，温泉酒店、染坊、镖局等体验项目丰富。距市区2小时车程。建议游览1天。",
        "rating": 4.6,
    },
    "红螺寺": {
        "description": "始建于东晋的千年古刹，有'南有普陀，北有红螺'之说。求姻缘非常灵验。三绝：御竹林的雌雄银杏、紫藤寄松、五百罗汉。位于怀柔区。建议游览2小时。",
        "rating": 4.5,
    },
    "潭柘寺": {
        "description": "北京最古老的寺庙，建于西晋，有'先有潭柘寺，后有北京城'之说。古银杏'帝王树'树龄逾千年。塔林、流杯亭是特色。位于门头沟区。建议游览2小时。",
        "rating": 4.5,
    },
    "国家大剧院": {
        "description": "巨大椭球形建筑浮于人工湖上，宛如一颗'水上明珠'。由法国建筑师保罗·安德鲁设计。歌剧厅、音乐厅、戏剧厅常年有高质量演出。建议游览1小时。",
        "rating": 4.5,
    },
    "地坛公园": {
        "description": "与天坛对应的祭地之坛，史铁生《我与地坛》让这里充满文学气息。银杏大道秋季金黄灿烂，是北京最美银杏观赏地之一。建议游览1-2小时。",
        "rating": 4.3,
    },
    "鼓楼/钟楼": {
        "description": "北京中轴线北端的地标，晨钟暮鼓曾为老北京报时。鼓楼可登高眺望中轴线景观，钟楼内的永乐大钟重63吨。建议游览1小时。",
        "rating": 4.4,
    },
    "烟袋斜街": {
        "description": "什刹海旁一条仅232米长的斜街，形似烟袋锅。明清时期是著名古玩交易市场。如今各类文创小店、咖啡茶馆聚集，文艺气息浓厚。建议游览30分钟。",
        "rating": 4.3,
    },
    "慕田峪长城": {
        "description": "明长城精华段，外国人最喜欢的长城。植被覆盖率高达96%，秋季红叶与长城相映成趣。敌楼密集，设施完善，有缆车和滑道。建议游览3小时。",
        "rating": 4.8,
    },
    "孔庙和国子监": {
        "description": "元明清三代国家最高学府和祭祀孔子的场所。国子监辟雍大殿是皇帝讲学之地，琉璃牌坊精美绝伦。孔庙大成殿供奉孔子牌位。建议游览1-2小时。",
        "rating": 4.5,
    },
}

BEIJING_RESTAURANTS = [
    {
        "name": "全聚德烤鸭店（前门店）", "address": "前门大街30号", "city": "北京",
        "rating": 4.6, "latitude": 39.8952, "longitude": 116.3973,
    },
    {
        "name": "便宜坊烤鸭店（鲜鱼口店）", "address": "鲜鱼口街65号", "city": "北京",
        "rating": 4.5, "latitude": 39.8931, "longitude": 116.3985,
    },
    {
        "name": "四季民福烤鸭店（故宫店）", "address": "南池子大街32号", "city": "北京",
        "rating": 4.7, "latitude": 39.9135, "longitude": 116.4008,
    },
    {
        "name": "大董烤鸭店（工体店）", "address": "工人体育场东路18号", "city": "北京",
        "rating": 4.7, "latitude": 39.9305, "longitude": 116.4493,
    },
    {
        "name": "东来顺饭庄（王府井店）", "address": "王府井大街198号", "city": "北京",
        "rating": 4.4, "latitude": 39.9145, "longitude": 116.4112,
    },
    {
        "name": "南门涮肉（天坛店）", "address": "天坛路87号", "city": "北京",
        "rating": 4.5, "latitude": 39.8805, "longitude": 116.4082,
    },
    {
        "name": "聚宝源（牛街总店）", "address": "牛街西里商业1号楼", "city": "北京",
        "rating": 4.8, "latitude": 39.8832, "longitude": 116.3621,
    },
    {
        "name": "爆肚冯（前门店）", "address": "前门大街门框胡同22号", "city": "北京",
        "rating": 4.4, "latitude": 39.8940, "longitude": 116.3970,
    },
    {
        "name": "护国寺小吃（总店）", "address": "护国寺街93号", "city": "北京",
        "rating": 4.3, "latitude": 39.9345, "longitude": 116.3720,
    },
    {
        "name": "姚记炒肝店", "address": "鼓楼东大街311号", "city": "北京",
        "rating": 4.3, "latitude": 39.9408, "longitude": 116.3985,
    },
    {
        "name": "海碗居（增光路总店）", "address": "增光路11号", "city": "北京",
        "rating": 4.4, "latitude": 39.9268, "longitude": 116.3352,
    },
    {
        "name": "庆丰包子铺（月坛店）", "address": "月坛北街3号", "city": "北京",
        "rating": 4.1, "latitude": 39.9175, "longitude": 116.3470,
    },
    {
        "name": "厉家菜（羊房胡同店）", "address": "羊房胡同11号", "city": "北京",
        "rating": 4.6, "latitude": 39.9358, "longitude": 116.3815,
    },
    {
        "name": "花家怡园（簋街总店）", "address": "东直门内大街235号", "city": "北京",
        "rating": 4.4, "latitude": 39.9392, "longitude": 116.4265,
    },
    {
        "name": "胡大饭馆（簋街总店）", "address": "东直门内大街233号", "city": "北京",
        "rating": 4.5, "latitude": 39.9390, "longitude": 116.4260,
    },
    {
        "name": "那家小馆（798店）", "address": "酒仙桥路4号798艺术区", "city": "北京",
        "rating": 4.3, "latitude": 39.9845, "longitude": 116.4950,
    },
    {
        "name": "京兆尹", "address": "五道营胡同2号", "city": "北京",
        "rating": 4.7, "latitude": 39.9445, "longitude": 116.4058,
    },
    {
        "name": "大董海参店（南新仓店）", "address": "东四十条甲22号", "city": "北京",
        "rating": 4.7, "latitude": 39.9298, "longitude": 116.4300,
    },
    {
        "name": "TRB Hutong", "address": "沙滩北街23号", "city": "北京",
        "rating": 4.6, "latitude": 39.9255, "longitude": 116.3995,
    },
    {
        "name": "烤串季（鼓楼店）", "address": "鼓楼东大街202号", "city": "北京",
        "rating": 4.2, "latitude": 39.9402, "longitude": 116.4020,
    },
    {
        "name": "小吊梨汤（白石桥店）", "address": "中关村南大街40号", "city": "北京",
        "rating": 4.4, "latitude": 39.9475, "longitude": 116.3250,
    },
    {
        "name": "四世同堂（车公庄店）", "address": "车公庄大街9号", "city": "北京",
        "rating": 4.3, "latitude": 39.9312, "longitude": 116.3530,
    },
    {
        "name": "门框胡同百年卤煮", "address": "门框胡同19号", "city": "北京",
        "rating": 4.3, "latitude": 39.8935, "longitude": 116.3965,
    },
    {
        "name": "陈记卤煮小肠", "address": "取灯胡同3号", "city": "北京",
        "rating": 4.4, "latitude": 39.8928, "longitude": 116.3955,
    },
    {
        "name": "富华斋饽饽铺", "address": "护国寺街85号", "city": "北京",
        "rating": 4.6, "latitude": 39.9348, "longitude": 116.3728,
    },
]


async def seed():
    from tortoise import Tortoise
    from src.setting import TORTOISE_ORM
    from src.model import Site, Restaurant

    await Tortoise.init(config=TORTOISE_ORM)
    print("数据库连接成功\n")

    # ======= 1. 修复餐厅表：补上缺少的列 =======
    from tortoise import connections
    conn = connections.get("default")
    try:
        await conn.execute_query("ALTER TABLE restaurant ADD COLUMN latitude FLOAT NULL")
        print("[OK] 添加 restaurant.latitude 列")
    except Exception:
        pass  # 已存在
    try:
        await conn.execute_query("ALTER TABLE restaurant ADD COLUMN longitude FLOAT NULL")
        print("[OK] 添加 restaurant.longitude 列")
    except Exception:
        pass

    # ======= 2. 更新北京景点详细描述和评分 =======
    updated = 0
    for name, info in BEIJING_SITE_DETAILS.items():
        site = await Site.filter(name=name, city__contains="北京").first()
        if site:
            site.description = info["description"]
            site.rating = info["rating"]
            site.recommend = info["rating"]  # recommend 用评分来排序
            await site.save()
            updated += 1
            print(f"  更新: {name} (评分 {info['rating']})")

    if updated == 0:
        print("  未找到可更新的北京景点，检查数据库是否有北京数据")
    else:
        print(f"\n[OK] 共更新 {updated} 个北京景点\n")

    # ======= 3. 添加缺失的重点北京景点 =======
    existing_names = set()
    all_beijing = await Site.filter(city__contains="北京").all()
    for s in all_beijing:
        existing_names.add(s.name)

    added = 0
    for name, info in BEIJING_SITE_DETAILS.items():
        if name not in existing_names:
            lat = 39.9163  # 北京默认坐标
            lng = 116.3971
            for s_name, s_info in BEIJING_SITE_DETAILS.items():
                if s_name == name:
                    # 从餐厅坐标反推（如果能匹配）
                    for rest in BEIJING_RESTAURANTS:
                        pass  # 不太有用
                    break
            await Site.create(
                name=name, city="北京", description=info["description"],
                rating=info["rating"], recommend=info["rating"],
                latitude=lat, longitude=lng,
            )
            added += 1
            print(f"  新增: {name}")

    if added > 0:
        print(f"\n[OK] 新增 {added} 个北京景点\n")
    else:
        print("  北京重点景点数据已齐全\n")

    # ======= 4. 清空并重导入北京餐厅 =======
    await Restaurant.filter(city__contains="北京").delete()
    print("  已清空旧北京餐厅数据")

    created = 0
    for r in BEIJING_RESTAURANTS:
        await Restaurant.create(
            name=r["name"], address=r["address"], city=r["city"],
            rating=r["rating"], latitude=r["latitude"], longitude=r["longitude"],
        )
        created += 1

    print(f"[OK] 导入 {created} 家北京餐厅\n")

    # ======= 5. 统计 =======
    site_count = await Site.filter(city__contains="北京").count()
    rest_count = await Restaurant.filter(city__contains="北京").count()
    print(f"=== 北京数据汇总 ===")
    print(f"  景点: {site_count} 个")
    print(f"  餐厅: {rest_count} 个")
    print(f"\n所有数据已就绪，可启动应用进行功能展示！")

    await Tortoise.close_connections()


if __name__ == "__main__":
    asyncio.run(seed())
