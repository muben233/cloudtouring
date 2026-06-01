"""
给缺失 image_url 的景点用高德 POI 搜索补图
用法: python -m src.patch_images
"""
import asyncio
import httpx
from tortoise import Tortoise
from src.setting import TORTOISE_ORM, AMAP_KEY
from src.model import Site


async def patch():
    await Tortoise.init(config=TORTOISE_ORM)

    # 找出所有缺图的：NULL 或 空字符串
    sites = await Site.filter(image_url__isnull=True).all()
    sites += await Site.filter(image_url="").all()

    print(f"缺图景点数: {len(sites)}")

    if not sites:
        print("没有需要补图的景点")
        await Tortoise.close_connections()
        return

    patched = 0
    async with httpx.AsyncClient(timeout=15.0) as client:
        for i, site in enumerate(sites):
            try:
                resp = await client.get("https://restapi.amap.com/v3/place/text", params={
                    "key": AMAP_KEY,
                    "keywords": site.name,
                    "city": site.city or "",
                    "types": "风景名胜|公园广场|国家级景点|纪念馆|寺庙道观|世界遗产|故居|博物馆",
                    "offset": 1,
                    "page": 1,
                    "extensions": "all",
                })
                data = resp.json()
                pois = data.get("pois", [])
                if pois:
                    photos = pois[0].get("photos", [])
                    if photos:
                        site.image_url = photos[0].get("url", "")
                        await site.save()
                        patched += 1
                        print(f"  [{i+1}/{len(sites)}] {site.name} ({site.city}) -> OK")
                    else:
                        print(f"  [{i+1}/{len(sites)}] {site.name} ({site.city}) -> 高德无图片")
                else:
                    print(f"  [{i+1}/{len(sites)}] {site.name} ({site.city}) -> 未找到匹配")

                await asyncio.sleep(0.1)  # QPS 限制
            except Exception as e:
                print(f"  [{i+1}/{len(sites)}] {site.name} -> 异常: {e}")
                await asyncio.sleep(0.5)

    print(f"\n完成: 补图 {patched}/{len(sites)}")
    await Tortoise.close_connections()


if __name__ == "__main__":
    asyncio.run(patch())
