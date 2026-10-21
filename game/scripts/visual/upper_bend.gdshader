shader_type canvas_item;
// 상체 그림의 부드러운 관절 (CharacterVisual.soft_joints).
// 상체 노드는 골반을 축으로 통째로 돌아간다. 그대로 두면 허리가 경첩처럼 꺾이고, 골반 아래로 늘어진
// 소매·머리카락 끝이 반대쪽으로 휘둘린다. 이 셰이더는 그림을 찍을 때 두 가지를 바로잡는다:
//   허리: 골반 높이와 그 아래는 제자리에 두고, 위로 waist_height 만큼 올라가며 서서히 상체 기울기를 따라간다
//   소매: 어깨 아래 옷자락이 총이 돈 각도의 일부(sleeve_share)만큼 어깨를 축으로 따라간다 (팔이 총을 따라 드는 느낌)
// 좌표는 모두 프레임 한 칸 안의 그림 px, 각도는 노드 rotation 과 같은 방향(라디안)이다.
// 같은 계산의 미리보기 도구: spirit-sniper/tools/bend-preview.js

// 지금 프레임이 스트립 텍스처에서 차지하는 UV 영역 (x, y, 너비, 높이)
uniform vec4 frame_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float cell = 384.0;
uniform vec2 hip = vec2(188.0, 298.0);
uniform vec2 shoulder = vec2(212.0, 274.0);
// 상체 노드가 돌아가 있는 각도, 총이 상체보다 더 돌아가 있는 각도
uniform float body_tilt = 0.0;
uniform float gun_tilt = 0.0;
uniform float waist_height = 14.0;
uniform float sleeve_share = 0.6;

// 노드의 modulate (피격 번쩍임·무적 깜빡임·실루엣): 정점 단계의 COLOR 로 들어오므로 넘겨받아 곱한다
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec2 about(vec2 p, vec2 center, float angle) {
	vec2 d = p - center;
	float c = cos(angle);
	float s = sin(angle);
	return center + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
}

// 옷자락이 총을 따라가는 정도: 어깨에서 멀수록 줄고, 어깨보다 아래·앞쪽(가슴과 소매)에만 걸린다
float sleeve_weight(vec2 p) {
	vec2 d = p - shoulder;
	return sleeve_share * (1.0 - smoothstep(8.0, 52.0, length(d))) * smoothstep(-4.0, 10.0, d.y) * smoothstep(-22.0, -6.0, d.x);
}

void fragment() {
	vec2 q = (UV - frame_rect.xy) / frame_rect.zw * cell;
	// 화면의 이 점에 올 그림 위치를 거꾸로 찾는다 (변형이 위치에 따라 달라서 몇 번 되풀이해 좁힌다)
	// 1) 허리: 노드가 이미 body_tilt 만큼 돌렸으므로, 골반 근처는 그만큼 되돌린다
	vec2 p1 = q;
	for (int k = 0; k < 4; k++) {
		p1 = about(q, hip, body_tilt * (1.0 - smoothstep(0.0, waist_height, hip.y - p1.y)));
	}
	// 2) 소매
	vec2 p = p1;
	for (int k = 0; k < 4; k++) {
		p = about(p1, shoulder, -gun_tilt * sleeve_weight(p));
	}
	if (p.x < 0.0 || p.y < 0.0 || p.x > cell || p.y > cell) {
		COLOR = vec4(0.0);
	} else {
		COLOR = texture(TEXTURE, frame_rect.xy + p / cell * frame_rect.zw) * tint;
	}
}
