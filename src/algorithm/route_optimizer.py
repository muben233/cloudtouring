"""
路径优化算法集 — DFS 精确解 + 遗传算法 + 模拟退火
用于求解 TSP（旅行商问题），优化景点游览顺序
"""
import math
import random
import time
from dataclasses import dataclass
from typing import List, Tuple, Optional


@dataclass
class RouteResult:
    order: List[int]        # 最优索引顺序 [2, 0, 1, 3] 表示第2个→第0个→第1个→第3个
    distance: float         # 总距离（公里）
    duration: float         # 总耗时（分钟）
    algorithm: str          # 使用的算法名称
    iterations: int         # 迭代次数


class RouteOptimizer:
    """
    路径优化器
    distance_matrix[i][j] = 从景点 i 到景点 j 的距离（公里）
    duration_matrix[i][j] = 从景点 i 到景点 j 的耗时（分钟）
    """

    def __init__(self, distance_matrix: List[List[float]], duration_matrix: List[List[float]]):
        self.n = len(distance_matrix)
        self.dist = distance_matrix
        self.dur = duration_matrix
        # 合并度量：距离权重 0.4 + 时间权重 0.6
        self.cost = [[
            d * 0.4 + t * 0.6 / 60.0
            for d, t in zip(d_row, t_row)
        ] for d_row, t_row in zip(distance_matrix, duration_matrix)]

    # ═══════════════════════════════════════════════
    # 算法一：DFS + 分支定界（精确解，适用于 ≤10 个景点）
    # ═══════════════════════════════════════════════

    def solve_dfs(self, timeout: float = 30.0) -> RouteResult:
        """DFS 穷举 + 剪枝，返回全局最优解"""
        best_order = list(range(self.n))
        best_cost = float("inf")
        start_time = time.time()
        visited_count = 0

        def dfs(current: int, visited: int, path: List[int], total_cost: float):
            nonlocal best_order, best_cost, visited_count
            visited_count += 1

            if time.time() - start_time > timeout:
                return  # 超时保护

            if visited == (1 << self.n) - 1:
                if total_cost < best_cost:
                    best_cost = total_cost
                    best_order = path.copy()
                return

            # 剪枝
            if total_cost >= best_cost:
                return

            for next_city in range(self.n):
                if not (visited & (1 << next_city)):
                    new_cost = total_cost + self.cost[current][next_city]
                    if new_cost < best_cost:
                        path.append(next_city)
                        dfs(next_city, visited | (1 << next_city), path, new_cost)
                        path.pop()

        for start in range(min(self.n, 3)):  # 只尝试前3个起点加速
            dfs(start, 1 << start, [start], 0.0)
            if time.time() - start_time > timeout:
                break

        return RouteResult(
            order=best_order,
            distance=self._calc_total(self.dist, best_order),
            duration=self._calc_total(self.dur, best_order),
            algorithm="DFS+分支定界",
            iterations=visited_count,
        )

    # ═══════════════════════════════════════════════
    # 算法二：遗传算法（适用于 >10 个景点的大规模问题）
    # ═══════════════════════════════════════════════

    def solve_genetic(
        self,
        pop_size: int = 100,
        generations: int = 200,
        mutation_rate: float = 0.15,
        elite_ratio: float = 0.1,
    ) -> RouteResult:
        """遗传算法求解 TSP"""
        if self.n <= 2:
            return RouteResult(order=list(range(self.n)), distance=0, duration=0,
                              algorithm="GA", iterations=0)

        # 初始化种群
        def random_route():
            route = list(range(self.n))
            random.shuffle(route)
            return route

        population = [random_route() for _ in range(pop_size)]

        def fitness(route: List[int]) -> float:
            return self._calc_total(self.cost, route)

        best_route = population[0]
        best_fit = fitness(best_route)

        elite_count = max(1, int(pop_size * elite_ratio))

        for gen in range(generations):
            # 评估
            scored = [(fitness(r), r) for r in population]
            scored.sort(key=lambda x: x[0])
            current_best = scored[0]

            if current_best[0] < best_fit:
                best_fit = current_best[0]
                best_route = current_best[1].copy()

            # 精英保留
            new_pop = [r for _, r in scored[:elite_count]]

            # 交叉 + 变异
            while len(new_pop) < pop_size:
                parent1 = self._tournament_select(scored)
                parent2 = self._tournament_select(scored)
                child = self._pmx_crossover(parent1, parent2)
                if random.random() < mutation_rate:
                    child = self._swap_mutation(child)
                new_pop.append(child)

            population = new_pop

        return RouteResult(
            order=best_route,
            distance=self._calc_total(self.dist, best_route),
            duration=self._calc_total(self.dur, best_route),
            algorithm=f"遗传算法(种群{pop_size},{generations}代)",
            iterations=generations * pop_size,
        )

    # ═══════════════════════════════════════════════
    # 算法三：模拟退火（适用于 8-20 个景点的中等规模）
    # ═══════════════════════════════════════════════

    def solve_simulated_annealing(
        self,
        initial_temp: float = 1000.0,
        cooling_rate: float = 0.995,
        min_temp: float = 0.01,
        iterations_per_temp: int = 50,
    ) -> RouteResult:
        """模拟退火算法求解 TSP"""

        current = list(range(self.n))
        random.shuffle(current)
        current_cost = self._calc_total(self.cost, current)
        best_route = current.copy()
        best_cost = current_cost

        temp = initial_temp
        total_iterations = 0

        while temp > min_temp:
            for _ in range(iterations_per_temp):
                total_iterations += 1
                # 2-opt 邻域跳转（比简单交换更高效）
                i, j = sorted(random.sample(range(self.n), 2))
                neighbor = current[:i] + current[i:j+1][::-1] + current[j+1:]
                neighbor_cost = self._calc_total(self.cost, neighbor)

                delta = neighbor_cost - current_cost
                if delta < 0 or random.random() < math.exp(-delta / temp):
                    current = neighbor
                    current_cost = neighbor_cost
                    if current_cost < best_cost:
                        best_route = current.copy()
                        best_cost = current_cost

            temp *= cooling_rate

        return RouteResult(
            order=best_route,
            distance=self._calc_total(self.dist, best_route),
            duration=self._calc_total(self.dur, best_route),
            algorithm=f"模拟退火(T={initial_temp:.0f},α={cooling_rate})",
            iterations=total_iterations,
        )

    # ═══════════════════════════════════════════════
    # 工具方法
    # ═══════════════════════════════════════════════

    def _calc_total(self, matrix: List[List[float]], order: List[int]) -> float:
        """按给定顺序计算路径总长度"""
        total = 0.0
        for i in range(len(order) - 1):
            total += matrix[order[i]][order[i + 1]]
        return round(total, 2)

    def _tournament_select(self, scored: List[Tuple[float, List[int]]], k: int = 3):
        """锦标赛选择"""
        candidates = random.sample(scored, min(k, len(scored)))
        return min(candidates, key=lambda x: x[0])[1]

    def _pmx_crossover(self, p1: List[int], p2: List[int]) -> List[int]:
        """部分映射交叉 (PMX)"""
        n = len(p1)
        child = [-1] * n
        i, j = sorted(random.sample(range(n), 2))

        # 复制 p1 的片段
        child[i:j+1] = p1[i:j+1]

        # 填充其余位置
        for k in range(i, j+1):
            if p2[k] not in child:
                pos = k
                while child[pos] != -1:
                    pos = p1.index(p2[pos]) if p2[pos] in p1 else (pos + 1) % n
                child[pos] = p2[k]

        for k in range(n):
            if child[k] == -1:
                child[k] = p2[k]

        return child

    def _swap_mutation(self, route: List[int]) -> List[int]:
        """交换变异"""
        r = route.copy()
        i, j = random.sample(range(len(r)), 2)
        r[i], r[j] = r[j], r[i]
        return r

    def auto_solve(self) -> RouteResult:
        """根据景点数量自动选择最优算法"""
        if self.n <= 8:
            return self.solve_dfs()
        elif self.n <= 20:
            return self.solve_simulated_annealing()
        else:
            return self.solve_genetic()


def split_days(order: List[int], durations: List[float], max_hours_per_day: float = 7.0) -> List[List[int]]:
    """
    智能分天：将优化后的景点顺序按游览时长拆分为多天
    durations[site_idx] = 该景点建议游览时长（小时）
    """
    days = []
    current_day = []
    current_hours = 0.0

    for idx in order:
        dur = durations[idx] if idx < len(durations) else 2.0
        if current_hours + dur > max_hours_per_day and current_day:
            days.append(current_day)
            current_day = [idx]
            current_hours = dur
        else:
            current_day.append(idx)
            current_hours += dur

    if current_day:
        days.append(current_day)

    return days


# 预设景点游览时长（小时）
DEFAULT_DURATIONS = {
    "博物馆": 3.0, "故宫": 4.0, "长城": 5.0, "寺庙": 1.5, "公园": 2.0,
    "动物园": 3.0, "乐园": 5.0, "故居": 1.0, "纪念馆": 1.5,
    "山": 6.0, "湖": 2.0, "古镇": 4.0, "步行街": 2.0, "广场": 1.0,
    "大熊猫": 2.5, "兵马俑": 3.0, "漓江": 4.0, "黄山": 8.0,
}
