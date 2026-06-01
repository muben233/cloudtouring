"""
批量补全现有景点数据：3张图、开放时间、电话、门票
按城市拉取高德 POI，一次性匹配
用法: python -m src.patch_full
"""
import asyncio, json, time
import httpx
from tortoise import Tortoise
from src.setting import TORTOISE_ORM, AMAP_KEY
from src.model import Site

SITE_TYPES = "风景名胜|公园广场|国家级景点|纪念馆|寺庙道观|世界遗产|故居|博物馆"


async def fetch_poi_map(client: httpx.AsyncClient, city: str):
    """拉取一个城市的所有高德 POI，返回 {name: full_poi_data}"""
    results = {}
    for page in range(1, 5):
        resp = await client.get("https://restapi.amap.com/v3/place/text", params={
            "key": AMAP_KEY,
            "keywords": "旅游景点|风景名胜",
            "city": city,
            "types": SITE_TYPES,
            "offset": 25,
            "page": page,
            "extensions": "all",
        })
        data = resp.json()
        if data.get("status") != "1":
            break
        pois = data.get("pois", [])
        if not pois:
            break
        for p in pois:
            name = p.get("name", "")
            if name:
                results[name] = p
        if len(pois) < 25:
            break
        await asyncio.sleep(0.1)
    return results


async def patch():
    await Tortoise.init(config=TORTOISE_ORM)

    cities = await Site.all().values_list("city", flat=True)
    cities = sorted(set(c for c in cities if c))
    print(f"涉及城市: {len(cities)}")

    patched_img = 0
    patched_time = 0
    patched_tel = 0
    patched_cost = 0

    async with httpx.AsyncClient(timeout=30.0) as client:
        for ci, city in enumerate(cities):
            print(f"[{ci+1}/{len(cities)}] {city} ...")
            poi_map = await fetch_poi_map(client, city)
            if not poi_map:
                continue

            # 该城市所有景点
            sites = await Site.filter(city__contains=city).all()
            city_img = city_time = city_tel = city_cost = 0

            for s in sites:
                poi = poi_map.get(s.name)
                if not poi:
                    continue

                updated = False

                # 补多图
                photos = poi.get("photos", [])
                if photos:
                    urls = [p.get("url", "") for p in photos[:3]]
                    urls = [u for u in urls if u]
                    if urls:
                        s.images = json.dumps(urls, ensure_ascii=False)
                        city_img += 1
                        updated = True

                # 补开放时间
                biz = poi.get("biz_ext", {})
                ot = biz.get("opentime2")
                if ot and not s.open_time:
                    s.open_time = ot[:500]
                    city_time += 1
                    updated = True

                # 补电话
                tel = poi.get("tel")
                if tel and not s.tel:
                    s.tel = tel[:50]
                    city_tel += 1
                    updated = True

                # 补门票
                cost = biz.get("cost")
                if cost and not s.cost:
                    s.cost = cost[:50]
                    city_cost += 1
                    updated = True

                if updated:
                    await s.save()

            patched_img += city_img
            patched_time += city_time
            patched_tel += city_tel
            patched_cost += city_cost
            print(f"  -> 图+{city_img} 时间+{city_time} 电话+{city_tel} 门票+{city_cost}")
            await asyncio.sleep(0.15)

    total = await Site.all().count()
    print(f"\n=== 补全完成 ===")
    print(f"多图: {patched_img}  开放时间: {patched_time}  电话: {patched_tel}  门票: {patched_cost}")
    print(f"总计: {total} 个景点")
    await Tortoise.close_connections()


if __name__ == "__main__":
    start = time.time()
    asyncio.run(patch())
    print(f"耗时: {time.time() - start:.0f}s")
