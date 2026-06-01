from dotenv import load_dotenv

load_dotenv()

import os
from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles
from tortoise.contrib.fastapi import register_tortoise
from src.setting import TORTOISE_ORM
from src.api.user import router as user_router
from src.api.plan import router as plan_router
from src.api.review import router as review_router
from src.api.site import router as site_router
from src.api.chat import router as chat_router
from src.api.community import router as community_router
from src.api.friend import router as friend_router
from src.api.favorite import router as favorite_router
from src.api.message import router as message_router
from src.api.restaurant import router as restaurant_router
from src.api.speech import router as speech_router
from src.api.home import router as home_router

app = FastAPI(title="景胜云游 Desktop API")

# 头像静态文件服务
uploads_dir = os.path.join(os.path.dirname(__file__), "..", "uploads", "avatars")
os.makedirs(uploads_dir, exist_ok=True)
app.mount("/uploads", StaticFiles(directory=os.path.dirname(uploads_dir)), name="uploads")


app.include_router(user_router)
app.include_router(plan_router)
app.include_router(review_router)
app.include_router(site_router)
app.include_router(chat_router)
app.include_router(community_router)
app.include_router(friend_router)
app.include_router(favorite_router)
app.include_router(message_router)
app.include_router(restaurant_router)
app.include_router(speech_router)
app.include_router(home_router)

@app.get("/ping")
async def ping():
    return {"message": "pong! "}


register_tortoise(
    app,
    config=TORTOISE_ORM,
    generate_schemas=True,
    add_exception_handlers=True,
)