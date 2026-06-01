"""
马蜂窝爬虫 Playwright 版 — 真实浏览器绕过反爬
用法: python -m src.mafengwo_spider
"""
import asyncio
import re
import json
import time
from playwright.async_api import async_playwright
from tortoise import Tortoise
from src.setting import TORTOISE_ORM
from src.model import Site

TARGET_CITIES = [
    "北京", "上海", "广州", "深圳",
    "成都", "重庆", "西安", "南京", "杭州", "苏州",
    "武汉", "长沙", "厦门", "青岛", "昆明", "大理",
    "桂林", "三亚", "拉萨", "哈尔滨",
]


class MafengwoSpider:
    async def run(self):
        await Tortoise.init(config=TORTOISE_ORM)
        async with async_playwright() as p:
            browser = await p.chromium.launch(
                headless=True,
                args=["--no-sandbox", "--disable-blink-features=AutomationControlled"]
            )
            context = await browser.new_context(
                user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36",
                viewport={"width": 1920, "height": 1080},
            )
            page = await context.new_page()

            total = 0
            for city_name in TARGET_CITIES:
                existing = await Site.filter(city__contains=city_name).count()
                if existing >= 40:
                    print(f"跳过 {city_name}: 已有 {existing} 个景点")
                    continue

                print(f"\n{'='*40}")
                print(f"正在抓取: {city_name}")
                print(f"{'='*40}")

                count = await self._scrape_city(page, city_name)
                total += count
                print(f"  → {city_name} 新增 {count} 个景点")
                await asyncio.sleep(2)

            await browser.close()
            print(f"\n总共新增 {total} 个景点")
        await Tortoise.close_connections()

    async def _scrape_city(self, page, city_name: str) -> int:
        """抓取单个城市的景点"""
        try:
            # 1. 搜索城市
            search_url = f"https://www.mafengwo.cn/search/s.php?q={city_name}&t=poi"
            await page.goto(search_url, wait_until="domcontentloaded", timeout=30000)
            await asyncio.sleep(3)  # 等 JS 渲染

            # 2. 提取页面中的 POI 数据
            html = await page.content()
            pois = set()

            # 从链接提取 poi ID
            links = await page.evaluate("""() => {
                const links = document.querySelectorAll('a[href*="/poi/"]');
                return Array.from(links).map(a => ({
                    href: a.href,
                    text: a.textContent.trim().substring(0, 50)
                }));
            }""")

            for link in links:
                href = link.get("href", "")
                text = link.get("text", "")
                match = re.search(r'/poi/(\d+)\.html', href)
                if match and text and len(text) > 1:
                    pois.add((match.group(1), text))

            print(f"  搜索发现 {len(pois)} 个 POI")

            # 3. 逐条抓取详情
            imported = 0
            for poi_id, poi_name in list(pois)[:30]:  # 最多 30 个
                detail = await self._scrape_poi_detail(page, poi_id, poi_name)
                if detail:
                    detail["city"] = detail.get("city") or city_name
                    if await self._save_site(detail):
                        imported += 1
                        print(f"    + {detail['name']} ({detail.get('city', '?')})")
                await asyncio.sleep(1.5)  # 反反爬

            return imported

        except Exception as e:
            print(f"  抓取 {city_name} 失败: {e}")
            return 0

    async def _scrape_poi_detail(self, page, poi_id: str, fallback_name: str) -> dict | None:
        """抓取景点详情"""
        url = f"https://www.mafengwo.cn/poi/{poi_id}.html"
        try:
            await page.goto(url, wait_until="domcontentloaded", timeout=20000)
            await asyncio.sleep(2)

            html = await page.content()

            # 用 JS 提取关键信息
            info = await page.evaluate("""() => {
                function getText(sel) {
                    const el = document.querySelector(sel);
                    return el ? el.textContent.trim() : '';
                }
                function getAttr(sel, attr) {
                    const el = document.querySelector(sel);
                    return el ? (el.getAttribute(attr) || '') : '';
                }

                // 提取页面中的 JSON 数据
                const scripts = document.querySelectorAll('script');
                let lat = null, lng = null;
                for (const s of scripts) {
                    const text = s.textContent || s.innerText || '';
                    const m = text.match(/"lat"\s*:\s*([0-9.]+)[,\s]*"lng"\s*:\s*([0-9.]+)/);
                    if (m) { lat = parseFloat(m[1]); lng = parseFloat(m[2]); break; }
                }

                return {
                    name: getText('h1') || getText('.poi-title') || getText('.title-main'),
                    desc: getText('.summary') || getText('.mfw-desc') || getText('.poi-desc'),
                    addr: getText('.address') || getText('.poi-addr'),
                    city: getText('.city') || getText('.breadcrumb a:last-child'),
                    img: getAttr('.cover-img img', 'src') || getAttr('.banner img', 'src'),
                    lat: lat,
                    lng: lng,
                };
            }""")

            name = info.get("name") or fallback_name
            if not name or len(name) < 2:
                return None

            return {
                "name": name.strip()[:80],
                "description": (info.get("desc") or info.get("addr") or "").strip()[:500],
                "city": info.get("city", "").strip()[:30],
                "latitude": info.get("lat"),
                "longitude": info.get("lng"),
                "image_url": info.get("img", "").strip()[:255],
            }

        except Exception as e:
            return None

    async def _save_site(self, detail: dict) -> bool:
        if not detail.get("name"):
            return False
        exists = await Site.filter(name=detail["name"]).exists()
        if exists:
            return False
        try:
            await Site.create(
                name=detail["name"],
                city=detail.get("city", ""),
                description=detail.get("description", ""),
                latitude=detail.get("latitude"),
                longitude=detail.get("longitude"),
                image_url=detail.get("image_url", ""),
            )
            return True
        except Exception:
            return False


async def main():
    spider = MafengwoSpider()
    await spider.run()


if __name__ == "__main__":
    asyncio.run(main())
