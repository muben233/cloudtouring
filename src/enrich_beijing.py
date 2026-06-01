"""
只为北京景点用 DeepSeek 生成详细描述
"""
import asyncio, json, time, httpx
from tortoise import Tortoise
from src.setting import TORTOISE_ORM, DEEPSEEK_API_KEY, DEEPSEEK_BASE_URL, DEEPSEEK_MODEL
from src.model import Site

BATCH = 10


async def main():
    await Tortoise.init(config=TORTOISE_ORM)

    sites = await Site.filter(city__contains="北京").all()
    print(f"北京景点: {len(sites)} 个")

    enriched = 0
    async with httpx.AsyncClient(timeout=90.0) as client:
        for i in range(0, len(sites), BATCH):
            batch = sites[i:i + BATCH]
            lines = []
            for s in batch:
                extra = f" 评分{s.rating}" if s.rating else ""
                lines.append(f"ID:{s.id} | {s.name} | {extra}")

            prompt = f"""你是中国旅游专家。为以下北京景点各写80-150字介绍，突出历史文化和特色，不要编造事实。
{chr(10).join(lines)}
返回JSON: key=景点ID(int), value=介绍文字。只输出JSON。"""

            resp = await client.post(
                f"{DEEPSEEK_BASE_URL}/chat/completions",
                headers={"Authorization": f"Bearer {DEEPSEEK_API_KEY}", "Content-Type": "application/json"},
                json={"model": DEEPSEEK_MODEL, "messages": [
                    {"role": "system", "content": "只输出JSON。key是景点ID(int)，value是介绍。"},
                    {"role": "user", "content": prompt}
                ], "max_tokens": 4096, "temperature": 0.7},
            )

            if resp.status_code != 200:
                print(f"  Batch {i // BATCH + 1} API error: {resp.status_code}")
                continue

            raw = resp.json()["choices"][0]["message"]["content"].strip()
            if raw.startswith("```"): raw = raw.split("\n", 1)[1]
            if raw.endswith("```"): raw = raw.rsplit("```", 1)[0]

            try:
                results = json.loads(raw)
            except Exception:
                print(f"  Parse error: {raw[:100]}")
                continue

            for sid_str, desc in results.items():
                sid = int(sid_str)
                for s in batch:
                    if s.id == sid:
                        s.description = desc[:200]
                        await s.save()
                        enriched += 1
                        break

            print(f"  [{i // BATCH + 1}/{(len(sites) + BATCH - 1) // BATCH}] {batch[0].name}..{batch[-1].name} OK", flush=True)
            await asyncio.sleep(0.3)

    print(f"\n完成: {enriched}/{len(sites)} 个北京景点已丰富描述")
    await Tortoise.close_connections()


if __name__ == "__main__":
    asyncio.run(main())
